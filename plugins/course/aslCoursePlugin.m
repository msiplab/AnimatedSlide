classdef aslCoursePlugin < asl.Plugin
    % ASLCOURSEPLUGIN  学習の記録と修了証 (@course / @summary) のプラグイン。ページ側は plugins/course/page.js (暗号は cert.js)
    %
    %   @course id=dsp2026 title="ディジタル信号処理" term="2026 後期" teacher="村松"   … 科目 (どのスライドに書いてもよい。最初の 1 つ)
    %   @course … submit="https://…"                                                     … 提出先 = 学務情報システムの小テストの URL (設定の courseSubmitUrl より優先。
    %                                                                                       前の名前 forms= も読む)
    %   @summary [test=final] [pass=60] [from=N] [title="学習のまとめ"] [seen=no]         … このスライドに学習のまとめ・まとめテスト (group=final の
    %                                                                                       クイズ) の点数・修了証のコード・控えの PDF を出す。コードは、ここまでの
    %                                                                                       スライド (解説を除く) を全部見て課題に答えたときだけ (seen=no で見た枚数を問わない)
    %   在籍番号は始めに聞き (設定の courseAskId)、答えの記録は見ている PC の中だけに残す (ブラウザは localStorage、
    %   MATLAB の発表窓は asl.learningDir のファイル)。コードは講師の公開鍵 (設定の certKeyFile) で暗号化し、入れる項目は
    %   設定の certCourse / certScore / certTime / certTasks / certDuration / certName で選ぶ。開くのは asl.certTool (講師の秘密鍵)。

    methods
        function obj = aslCoursePlugin(varargin)
            obj@asl.Plugin(varargin{:});
        end

        function item = build(~, kind, ~, args, ~)
            item = args;
            item.kind = string(kind);
        end

        function [items, nSteps, msgs] = export(~, items, k, ~, ctx)
            msgs = strings(0, 1);
            nSteps = 0;
            for i = 1:numel(items)
                it = items{i};
                switch it.kind
                    case "course"
                        if ~isfield(it, "submit") && isfield(it, "forms"), it.submit = it.forms; end   % 前の名前
                        if isfield(it, "forms"), it = rmfield(it, "forms"); end
                        for f = ["id", "title", "term", "teacher", "submit"]
                            if isfield(it, f), it.(f) = string(it.(f)); else, it.(f) = ""; end
                        end
                        if strlength(it.id) == 0
                            msgs(end+1) = sprintf("スライド %d: @course に id= (科目の記号。例 dsp2026) がありません", k); %#ok<AGROW>
                        elseif ~isempty(regexp(it.id, '[^\x21-\x7e]', 'once'))
                            msgs(end+1) = sprintf("スライド %d: @course の id は英数字と記号だけにしてください (%s)", k, it.id); %#ok<AGROW>
                        end
                    case "summary"
                        f = str2double(string(getf(it, "from", "NaN")));
                        if isnan(f), f = ctx.nSteps + 1; end
                        it.from = f;
                        nSteps = max(nSteps, f);
                        it.test = string(getf(it, "test", ""));
                        p = str2double(string(getf(it, "pass", "NaN")));
                        if ~isnan(p) && (p < 0 || p > 100)
                            msgs(end+1) = sprintf("スライド %d: @summary の pass は 0〜100 (点) にしてください", k); %#ok<AGROW>
                            p = NaN;
                        end
                        if isnan(p), it.pass = []; else, it.pass = p; end
                end
                items{i} = it;
            end
        end

        function [conf, msgs] = exportConfig(~, cfg, ~)
            % 設定の［修了証の公開鍵］からページに鍵だけを渡す (この PC のパスは書かない。秘密鍵は断る)
            conf = struct(certKeyFile="", certKey="", certKid="");
            msgs = strings(0, 1);
            if ~isfield(cfg, "certKeyFile") || strlength(string(cfg.certKeyFile)) == 0, return; end
            f = string(cfg.certKeyFile);
            if isfield(cfg, "outDir") && ~isfile(f), f = fullfile(string(cfg.outDir), f); end
            try
                j = jsondecode(fileread(f, Encoding="UTF-8"));
            catch err
                msgs(end+1) = sprintf("修了証の公開鍵が読めません: %s (%s)", string(cfg.certKeyFile), err.message);
                return
            end
            if isfield(j, "type") && string(j.type) == "asl-cert-private-key"
                msgs(end+1) = "修了証の公開鍵に秘密鍵のファイルが選ばれています。資料には入れません (…_public.json を選んでください)";
                return
            end
            if ~isfield(j, "type") || string(j.type) ~= "asl-cert-public-key" || ~isfield(j, "spki")
                msgs(end+1) = sprintf("修了証の公開鍵のファイルではありません: %s", string(cfg.certKeyFile));
                return
            end
            conf.certKey = string(j.spki);
            conf.certKid = string(j.kid);
        end
    end
end

function v = getf(s, name, default)
if isfield(s, name), v = s.(name); else, v = default; end
end
