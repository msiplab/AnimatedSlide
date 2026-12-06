function writeTimeline(tl, file)
% WRITETIMELINE  ビューワーに渡す timeline.json を書く
%
%   asl.writeTimeline(tl, "lecture_out/viewer/timeline.json")
%
%   tl の「並び」はセル配列にしておく (jsonencode は 1 要素の構造体配列を配列にしないため)。

d = fileparts(file);
if strlength(d) > 0 && ~isfolder(d), mkdir(d); end
fid = fopen(file, "w", "n", "UTF-8");
if fid < 0, error("asl:writeTimeline", "書き込めません: %s", file); end
c = onCleanup(@() fclose(fid));
fprintf(fid, "%s", jsonencode(tl, PrettyPrint=true));
end
