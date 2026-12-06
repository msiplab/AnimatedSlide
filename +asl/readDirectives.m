function [T, out] = readDirectives(src, out)
% READDIRECTIVES  台本 (.md) から AnimatedSlide の @ 行を抜き出し、残りを VoicedSlide 用の台本として書く
%
%   [T, filtered] = asl.readDirectives("lecture_script.md", "lecture_out/script_filtered.md")
%   [T, filtered] = asl.readDirectives("lecture_script.md")     % filtered は一時フォルダに書く
%
%   T : table (slide, order, kind, pos, args, raw)。slide はその @ 行の属するスライド番号、
%       order はスライドの中での順番。pos は位置引数 (string 配列)、args は 名前=値 の構造体 (セル)。
%   抜き出すのは @char / @expr / @say / @cue / @wait / @hide と、プラグインの語 (asl.plugins の directives。@chart など)。
%   @en / @ja / @rate / @padBefore / @padAfter と [*語] は VoicedSlide の記法なので残す (slc.readScript が読む)。
%   .csv やフォルダの台本には @ 行はないので、T は空、out は src のまま。

arguments
    src string
    out string = ""
end
P = asl.plugins();
kinds = ["char", "expr", "say", "cue", "wait", "hide", [P.directives]];   % 本体の語 + プラグインの語 (@chart など)
T = table(zeros(0, 1), zeros(0, 1), strings(0, 1), cell(0, 1), cell(0, 1), strings(0, 1), ...
    VariableNames=["slide", "order", "kind", "pos", "args", "raw"]);
[~, ~, ext] = fileparts(src);
if isfolder(src) || lower(ext) == ".csv"
    out = src;
    return
end
if strlength(out) == 0
    out = fullfile(asl.privateTmp(), "script_filtered.md");     % 台本の本文を含むので、同期されない非公開のフォルダに (使い終わったら消える)
end

txt = string(asl.readText(src));
lines = splitlines(txt);
keep = true(numel(lines), 1);
cur = 0; order = 0; inComment = false;
for i = 1:numel(lines)
    ln = strtrim(lines(i));
    % <!-- … --> の中は見ない (slc.readScript が消す)
    if inComment
        if contains(ln, "-->"), inComment = false; end
        continue
    end
    if startsWith(ln, "<!--") && ~contains(ln, "-->"), inComment = true; continue; end
    hdr = regexp(ln, '^#+\s*(?:slide|スライド)?\s*(\d+)', 'tokens', 'once', 'ignorecase');
    if ~isempty(hdr)
        cur = str2double(hdr(1)); order = 0;
        continue
    end
    if cur == 0 || ~startsWith(ln, "@"), continue; end
    ln = regexprep(ln, '\s*<!--.*?-->\s*$', '');   % 行末のコメント
    d = asl.parseDirective(ln);
    if isempty(d) || ~ismember(d.kind, kinds), continue; end
    order = order + 1;
    T(end+1, :) = {cur, order, d.kind, {d.pos}, {d.args}, d.raw}; %#ok<AGROW>
    keep(i) = false;
end

d = fileparts(out);
if strlength(d) > 0 && ~isfolder(d), mkdir(d); end
fid = fopen(out, "w", "n", "UTF-8");
if fid < 0, error("asl:readDirectives", "書き込めません: %s", out); end
c = onCleanup(@() fclose(fid));
fprintf(fid, "%s", strjoin(lines(keep), newline));
end
