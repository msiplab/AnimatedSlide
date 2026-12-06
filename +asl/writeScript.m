function writeScript(file, S, T)
% WRITESCRIPT  セリフ table と @ 行の table を台本 (.md) に書く (asl.readScript で読み戻せる形)
%
%   asl.writeScript("lecture_script.md", S, T)
%
%   スライドごとに「# slide N」、@rate / @padBefore / @padAfter (NaN でないとき)、@ 行 (T.raw、書いた順)、
%   日本語のセリフ、英語があれば「@en」と英語のセリフ。台本のコメント (<!-- … -->) と空行の並びは残らない。
%   アプリの［台本を保存］と［📝 台本で編集する…］(TeX・pptx のセリフを台本に移す) が使う (0.33.0)。
%   [*@名前] (tex の \pointhere の位置) はそのまま書く (指し棒は PDF の位置を読むので、同じ PDF なら効く)。

arguments
    file string
    S table
    T table
end
lines = strings(0, 1);
for k = 1:height(S)
    lines(end+1, 1) = sprintf("# slide %d", k); %#ok<AGROW>
    for v = ["rate", "padBefore", "padAfter"]
        if ismember(v, string(S.Properties.VariableNames)) && ~isnan(S.(v)(k))
            lines(end+1, 1) = "@" + v + " " + string(S.(v)(k)); %#ok<AGROW>
        end
    end
    if ~isempty(T)
        R = sortrows(T(T.slide == k, :), "order");
        lines = [lines; R.raw(:)]; %#ok<AGROW>
    end
    if strlength(S.text(k)) > 0, lines(end+1, 1) = S.text(k); end %#ok<AGROW>
    if strlength(S.textEn(k)) > 0, lines = [lines; "@en"; S.textEn(k)]; end %#ok<AGROW>
    lines(end+1, 1) = ""; %#ok<AGROW>
end
d = fileparts(file);
if strlength(d) > 0 && ~isfolder(d), mkdir(d); end
fid = fopen(file, "w", "n", "UTF-8");
if fid < 0, error("asl:writeScript", "書き込めません: %s", file); end
c = onCleanup(@() fclose(fid));
fprintf(fid, "%s", strjoin(lines, newline));
end
