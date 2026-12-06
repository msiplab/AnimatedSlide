classdef PresetPlugin < asl.Plugin
    % PRESETPLUGIN  宣言だけのプラグイン (利用者が足すもの。plugin.json の "type": "preset")。コードは持たない
    %
    %   plugin.json:
    %     {"id": "lab-theme", "name": "研究室のテーマ", "version": "1.0.0", "type": "preset", "directives": ["theme"],
    %      "presets": {"title": ["bg image=bg-title.png motion=zoom-in dim=0.2", "fg text=\"{text}\" at=0.5,0.12 size=64"],
    %                  "qa":    ["bg color=#1d3557", "fg text=\"Q&A\" at=0.85,0.08"]}}
    %   台本の「@theme title text="ようこそ"」が、ひな形の @ 行 (@bg / @fg / @expr など本体と組み込みのプラグインの語) に展開される。
    %   {名前} には同じ名前の引数が入る (無ければ空)。image= / video= / data= の相対パスはプラグインのフォルダから探す。
    %   ひな形の中に別のひな形の語を書いてもよい (3 段まで)。展開は asl.buildSteps が行う (asl.pluginFor が作る)。

    methods
        function obj = PresetPlugin(varargin)
            obj@asl.Plugin(varargin{:});
        end

        function [rows, msgs] = expand(obj, ~, pos, args, k)
            % rows: 構造体配列 (kind, pos, args)。pos(1) か args.name がひな形の名前
            rows = repmat(struct(kind="", pos={strings(1, 0)}, args=struct()), 0, 1);
            msgs = strings(0, 1);
            name = "";
            if ~isempty(pos), name = string(pos(1)); elseif isfield(args, "name"), name = string(args.name); end
            P = obj.presets();
            if strlength(name) == 0 || ~isKey(P, name)
                have = strjoin(keys(P)', ", ");
                msgs(end+1) = sprintf("スライド %d: %s に「%s」がありません (あるもの: %s)", k, obj.Id, name, have);
                return
            end
            lines = P(name); lines = lines{1};
            for ln = lines(:)'
                t = ln;
                for f = string(fieldnames(args))'                     % {名前} を引数で置き換える
                    t = replace(t, "{" + f + "}", string(args.(f)));
                end
                t = regexprep(t, '\{\w+\}', '');
                d = asl.parseDirective("@" + strtrim(t));
                if isempty(d), msgs(end+1) = sprintf("スライド %d: %s のひな形が読めません: %s", k, obj.Id, ln); continue; end %#ok<AGROW>
                a = d.args;
                for f = ["image", "video", "data"]                     % 素材はプラグインのフォルダから
                    if isfield(a, f) && strlength(string(a.(f))) > 0 && isfile(fullfile(obj.Dir, string(a.(f))))
                        a.(f) = string(fullfile(obj.Dir, string(a.(f))));
                    end
                end
                rows(end+1, 1) = struct(kind=string(d.kind), pos={d.pos}, args=a); %#ok<AGROW>
            end
        end

        function P = presets(obj)
            % plugin.json の presets を名前 → 行の並び (dictionary) で。jsondecode はフィールド名を x__ のように変えてしまい、
            % 日本語の名前 (「表紙」「結論」) が区別できなくなるので、JSON の文字列をそのまま読む
            persistent cache
            if isempty(cache), cache = dictionary(string.empty, {}); end
            if isKey(cache, obj.Dir), c = cache(obj.Dir); P = c{1}; return; end
            P = dictionary(string.empty, {});
            txt = asl.readText(fullfile(obj.Dir, "plugin.json"));
            m = regexp(txt, '"presets"\s*:\s*\{', "once", "end");
            if isempty(m), cache(obj.Dir) = {P}; return; end
            body = extractAfter(txt, m);
            depth = 1; j = 0;                                          % presets の { … } の終わりまで
            for i = 1:strlength(body)
                ch = extractBetween(body, i, i);
                if ch == "{", depth = depth + 1; elseif ch == "}", depth = depth - 1; end
                if depth == 0, j = i; break; end
            end
            if j > 0, body = extractBefore(body, j); end
            t = regexp(body, '"((?:[^"\\]|\\.)*)"\s*:\s*\[((?:[^\[\]])*)\]', "tokens");
            for i = 1:numel(t)
                nm = unescape(t{i}{1});
                ls = regexp(t{i}{2}, '"((?:[^"\\]|\\.)*)"', "tokens");
                P(nm) = {cellfun(@(c) unescape(c{1}), ls)};
            end
            cache(obj.Dir) = {P};
        end
    end
end

function s = unescape(s)
% JSON の文字列の \" \\ \n \t \uXXXX を戻す
s = string(s);
s = regexprep(s, '\\u([0-9A-Fa-f]{4})', '${char(hex2dec($1))}');
s = replace(s, ["\n", "\t", "\""", "\/", "\\"], [newline, char(9), """", "/", "\"]);   % MATLAB の "…" は \ を展開しないので、これで 1 本の \
end
