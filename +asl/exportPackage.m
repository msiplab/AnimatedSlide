function file = exportPackage(viewerDir, file, opts)
% EXPORTPACKAGE  発表の素材一式 (viewer フォルダ) を配布用のコンテンツファイル .aslpres にまとめる
%
%   file = asl.exportPackage(viewerDir, "talk.aslpres")
%   file = asl.exportPackage(viewerDir, "talk.aslpres", Title="講義 3 回目")
%
%   .aslpres は zip (中身: index.html と web のページ、media/ の素材、timeline.json、manifest.json)。
%   開くもの: asl.openPackage (MATLAB)、専用ビューワー (aslViewer を MATLAB Compiler で単独アプリに)、
%   PWA (docs/pwa。ブラウザだけで動く)。中身の出所と表示義務は CREDITS.md を参照。

arguments
    viewerDir string
    file string
    opts.Title string = ""
end
viewerDir = slc.toAbs(viewerDir);
tlFile = fullfile(viewerDir, "timeline.json");
if ~isfile(tlFile), error("asl:noTimeline", "timeline.json がありません: %s (先に書き出してください)", viewerDir); end
tl = jsondecode(asl.readText(tlFile));
n = numel(tl.slides);                          % セル配列でも構造体配列でも numel で枚数

man = struct(format="aslpres", formatVersion=1, generator="AnimatedSlide " + asl.version(), ...
    title=opts.Title, created=string(datetime("now", Format="yyyy-MM-dd'T'HH:mm:ss")), nSlides=n, entry="index.html", ...
    notice="同梱物の出所と表示義務は AnimatedSlide の CREDITS.md を参照。pyopenjtalk で合成した声を含む場合は HTS Voice「Mei」か「NIT ATR503 M001」(名古屋工業大学、CC BY 3.0) の表示が必要。");
fid = fopen(fullfile(viewerDir, "manifest.json"), "w", "n", "UTF-8");
fprintf(fid, "%s", jsonencode(man, PrettyPrint=true)); fclose(fid);

if ~endsWith(lower(file), ".aslpres"), file = file + ".aslpres"; end
file = slc.toAbs(file);
d = fileparts(file);
if strlength(d) > 0 && ~isfolder(d), mkdir(d); end
if isfile(file), delete(file); end
e = dir(viewerDir);
names = string({e(~ismember({e.name}, {'.', '..'})).name});
tmp = file + ".zip";                           % MATLAB の zip は拡張子が .zip でないと .zip を足すので、いったん .zip で作る
zip(tmp, cellstr(names), viewerDir);
movefile(tmp, file, "f");
end
