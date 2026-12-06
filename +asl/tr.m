function s = tr(s)
% TR  画面の文を画面の言語 (slc.uiLang) に訳す (日本語 / 英語。VoicedSlide 1.3.0 と同じ仕組み)
%
%   s = asl.tr("日本語の文")   % 英語のときは resources/i18n_en.csv の英語。無ければ SlideCore の表 (slc.tr)、それも無ければ日本語のまま
%   日本語の文がそのまま鍵 (コードの文と表の ja の列が 1 字も違わないこと)。sprintf の書式は訳してから数を入れる
%   (訳しても %d・%s などの数と順番を変えない)。LLM への依頼文・合成するセリフ・データの文・正規表現は訳さない。
%   画面の言語は slc.uiLang (MATLAB を通して 1 つ。アプリは起動時に getpref("VoicedSlide", "uiLang") で決める)。

persistent map
if slc.uiLang() == "ja", return; end
if isempty(map)
    map = containers.Map("KeyType", "char", "ValueType", "any");
    root = asl.appRoot();
    pf = dir(fullfile(root, "plugins", "*", "i18n_en.csv"));       % 組み込みのプラグインの表 (見出し・設定の文)
    for f = [string(fullfile(root, "resources", "i18n_en.csv")), string(fullfile({pf.folder}, {pf.name}))]
        if ~isfile(f), continue; end
        L = readlines(f, Encoding="UTF-8");        % fileread・readtable は 4 バイトの文字 (絵文字) を壊す
        t = regexp(L(2:end), '^"((?:[^"]|"")*)","((?:[^"]|"")*)"$', "tokens", "once");
        for i = 1:numel(t)
            if isempty(t{i}), continue; end
            ja = replace(string(t{i}{1}), '""', '"'); en = replace(string(t{i}{2}), '""', '"');
            if strlength(en) > 0, map(char(ja)) = en; end
        end
    end
end
if isstring(s) && ~isscalar(s), s = arrayfun(@asl.tr, s); return; end
if isKey(map, char(s))
    e = map(char(s));
    if ischar(s), s = char(e); else, s = e; end
else
    s = slc.tr(s);                                % 共通の部品の文 (SlideCore の表)
end
end
