classdef aslQuizPlugin < asl.Plugin
    % ASLQUIZPLUGIN  クイズと分岐 (@quiz / @branch / @goto) のプラグイン。ページ側は plugins/quiz/page.js
    %
    %   @quiz id=q1 q="PSNR の単位は？" choices="dB|%|秒" answer=1        … 選択式。answer = 正解の番号 (1 始まり。0 = 正解なし = アンケート)
    %   @quiz … from=2 right="やったね" wrong="おしい！"                  … 出す段階 (既定: このスライドの最後の段階の次)、反応のセリフ (吹き出し)
    %   @quiz … at=0.3,0.2,0.6                                             … パネルの場所と幅 (x,y,w。スライドの割合。既定 0.08,0.12,0.64)
    %   @branch on=q1 correct=next wrong=slide:7 [c2=slide:9]              … このスライドから次へ進むとき、q1 の答えで行き先を変える
    %   @goto slide:12 [when=q1.wrong|q1.correct|q1.c2|q1.none]            … このスライドから次へ進むとき (条件が合えば) ここへ
    %   行き先: next (次) / slide:N / end (最後) / stay (このスライドに留まる)。前のスライドのクイズの答えも使える (id で引く)。
    %   学習 (0.19.0):
    %   @quiz … pass=yes                                                   … 正解するまで次へ進めない (既定は設定の quizPass)。間違えたら「もう一度」
    %   @quiz … explain=slide:12-13                                        … 間違えたら解説のスライドを見せてから、もう一度 (解説のスライドはふつうの順では飛ばす)
    %   @quiz … shuffle=yes                                                … 選択肢の並びを学生ごとに変える (既定は設定の quizShuffle。答えの番号は元の順)
    %   @quiz … group=final [feedback=yes]                                 … まとめテストの問題 (やり直しなし。正誤は見せない。点数は plugins/course の @summary)
    %   答えは画面のクリックか数字のキー。発表窓は答えを OnEvent の plugin {id:"quiz", name:"answer", …} で MATLAB に送り、
    %   イベントログ (cfg.recordSession) には番号と正誤と秒数だけを残す。

    methods
        function obj = aslQuizPlugin(varargin)
            obj@asl.Plugin(varargin{:});
        end

        function item = build(~, kind, pos, args, ~)
            item = args;
            item.kind = string(kind);
            if kind == "goto" && ~isempty(pos), item.to = string(pos(1)); end
        end

        function [items, nSteps, msgs] = export(~, items, k, ~, ctx)
            msgs = strings(0, 1);
            nSteps = 0;
            base = ctx.nSteps;
            keep = true(1, numel(items));
            for i = 1:numel(items)
                it = items{i};
                switch it.kind
                    case "quiz"
                        if ~isfield(it, "id") || strlength(string(it.id)) == 0, it.id = "q" + k + "_" + i; end
                        it.id = string(it.id);
                        if ~isfield(it, "q"), it.q = ""; end
                        ch = strtrim(split(string(getf(it, "choices", "")), "|"))';
                        ch = ch(strlength(ch) > 0);
                        if numel(ch) < 2 || numel(ch) > 9
                            msgs(end+1) = sprintf("スライド %d: クイズ %s の choices は 2〜9 個にしてください (| で区切る)", k, it.id); %#ok<AGROW>
                            keep(i) = false; continue
                        end
                        it.choices = cellstr(ch);           % jsonencode で配列に
                        a = str2double(string(getf(it, "answer", "0")));
                        if isnan(a) || a < 0 || a > numel(ch) || a ~= round(a)
                            msgs(end+1) = sprintf("スライド %d: クイズ %s の answer は 0〜%d の番号にしてください (0 = 正解なし)", k, it.id, numel(ch)); %#ok<AGROW>
                            a = 0;
                        end
                        it.answer = a;
                        f = str2double(string(getf(it, "from", "NaN")));
                        if isnan(f), f = base + 1; end          % 既定: 印と @cue の段階の次 (問題を出す段階を 1 つ足す)
                        it.from = f;
                        nSteps = max(nSteps, f);
                        if isfield(it, "explain")
                            [ok, it.explain] = slideList(string(it.explain), ctx.nSlides);
                            if ~ok, msgs(end+1) = sprintf("スライド %d: クイズ %s の explain が分かりません (slide:N か slide:N-M)", k, it.id); end %#ok<AGROW>
                            if any(str2double(split(replace(it.explain, "slide:", ""), [",", "-"])) == k)
                                msgs(end+1) = sprintf("スライド %d: クイズ %s の explain にクイズのスライド自身は入れられません", k, it.id); %#ok<AGROW>
                                it = rmfield(it, "explain");
                            end
                        end
                        if isfield(it, "group"), it.group = string(it.group); end
                        if isfield(it, "group") && it.answer == 0
                            msgs(end+1) = sprintf("スライド %d: テストの問題 %s に answer (正解の番号) がありません", k, it.id); %#ok<AGROW>
                        end
                    case {"branch", "goto"}
                        for t = ["correct", "wrong", "none", "to", "c1", "c2", "c3", "c4", "c5", "c6", "c7", "c8", "c9"]
                            if ~isfield(it, t), continue; end
                            [ok, it.(t)] = target(string(it.(t)), ctx.nSlides);
                            if ~ok, msgs(end+1) = sprintf("スライド %d: @%s の行き先が分かりません: %s=%s (next / slide:N / end / stay)", k, it.kind, t, string(it.(t))); end %#ok<AGROW>
                        end
                        if it.kind == "branch" && ~isfield(it, "on")
                            msgs(end+1) = sprintf("スライド %d: @branch に on= (クイズの id) がありません", k); %#ok<AGROW>
                        end
                end
                items{i} = it;
            end
            items = items(keep);
        end
    end
end

function [ok, t] = target(t, n)
t = lower(strtrim(t));
ok = ismember(t, ["next", "end", "stay"]);
m = regexp(t, '^slide:(\d+)$', 'tokens', 'once');
if ~isempty(m)
    v = str2double(m{1}); ok = v >= 1 && v <= n;
end
end

function [ok, t] = slideList(t, n)
% "slide:7" / "slide:7-9" / "7,9" → "slide:7-9" の形のまま返し、番号が 1〜n か確かめる
t = lower(strtrim(t));
v = str2double(split(replace(t, "slide:", ""), [",", "-"]));
ok = ~isempty(v) && all(~isnan(v)) && all(v >= 1 & v <= n & v == round(v));
end

function v = getf(s, name, default)
if isfield(s, name), v = s.(name); else, v = default; end
end
