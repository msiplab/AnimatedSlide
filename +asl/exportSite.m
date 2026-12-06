function out = exportSite(siteDir, opts)
% EXPORTSITE  複数の発表 (.aslpres) を一覧する index.html と、共通のビューワー (PWA) を 1 つのフォルダにまとめる
%
%   asl.exportSite("site", Add="talk1.aslpres", Title="講義 3 回目")   % 発表を足して一覧を作り直す
%   asl.exportSite("site", Add=viewerDir, Title="…")                   % viewer フォルダから .aslpres を作って足す
%   asl.exportSite("site")                                             % 一覧とビューワーを作り直すだけ
%   asl.exportSite("site", Remove="talk1")                             % 外す
%
%   できるフォルダ (Web サーバー (研究室のサーバー・GitHub Pages・python3 -m http.server) に置く):
%       site/index.html          … 発表の一覧。選ぶと viewer/ が開いて、その .aslpres を読む
%       site/viewer/             … 共通のビューワー (PWA。tools/buildPwa と同じもの)。版を上げたらここだけ入れ替える
%       site/talks/<名前>.aslpres … 発表のファイル
%       site/talks/catalog.json  … 一覧 (題・枚数・日付)。Title を省くと .aslpres の manifest.json の題
%   一覧の項目は viewer/?open=../talks/<名前>.aslpres を開く (PWA の ?open=)。ブラウザは file:// からの fetch を
%   許さないので、この形は http で配るときのもの。ファイルで配るときは asl.exportStandalone を使う。

arguments
    siteDir string
    opts.Add string = ""
    opts.Title string = ""
    opts.Remove string = ""
    opts.SiteTitle string = "AnimatedSlide の発表"
    opts.Viewer logical = true
end
siteDir = slc.toAbs(siteDir);
talksDir = fullfile(siteDir, "talks");
if ~isfolder(talksDir), mkdir(talksDir); end
catFile = fullfile(talksDir, "catalog.json");
cat = struct("file", {}, "title", {}, "nSlides", {}, "created", {});
if isfile(catFile)
    c = jsondecode(asl.readText(catFile));
    for i = 1:numel(c)
        if iscell(c), ci = c{i}; else, ci = c(i); end
        cat(end+1) = struct(file=string(ci.file), title=string(ci.title), nSlides=ci.nSlides, created=string(ci.created)); %#ok<AGROW>
    end
end

% --- 足す ---
if strlength(opts.Add) > 0
    src = slc.toAbs(opts.Add);
    if isfolder(src)                                   % viewer フォルダ → .aslpres を作る
        [~, nm] = fileparts(fileparts(src)); if strlength(nm) == 0, nm = "talk"; end
        nm = regexprep(nm, '_out$', '');
        src = asl.exportPackage(src, fullfile(tempdir, nm + ".aslpres"), Title=opts.Title);
    end
    if ~isfile(src), error("asl:noPackage", "ファイルがありません: %s", src); end
    [~, nm] = fileparts(src);
    dst = fullfile(talksDir, nm + ".aslpres");
    if ~strcmp(src, dst), copyfile(src, dst); end
    man = readManifest(dst);
    title = opts.Title;
    if strlength(title) == 0 && isfield(man, "title"), title = string(man.title); end
    if strlength(title) == 0, title = nm; end
    nS = 0; if isfield(man, "nSlides"), nS = man.nSlides; end
    created = string(datetime("now", Format="yyyy-MM-dd")); if isfield(man, "created"), created = extractBefore(string(man.created) + "T", "T"); end
    cat(strcmp([cat.file], nm + ".aslpres")) = [];
    cat(end+1) = struct(file=nm + ".aslpres", title=title, nSlides=nS, created=created);
end
% --- 外す ---
if strlength(opts.Remove) > 0
    nm = regexprep(opts.Remove, '\.aslpres$', '');
    cat(strcmp([cat.file], nm + ".aslpres")) = [];
    f = fullfile(talksDir, nm + ".aslpres"); if isfile(f), delete(f); end
end
% catalog.json (セル配列で書く: 1 件でも配列に)
items = arrayfun(@(c) c, cat, UniformOutput=false);
fid = fopen(catFile, "w", "n", "UTF-8"); fprintf(fid, "%s", jsonencode(items(:)', PrettyPrint=true)); fclose(fid);

% --- 共通のビューワー (PWA) ---
if opts.Viewer
    root = asl.appRoot();
    dst = fullfile(siteDir, "viewer");
    if isfile(fullfile(root, "tools", "buildPwa.m"))
        addpath(fullfile(root, "tools"));
        buildPwa(dst);
    else
        % MATLAB Drive に配った写しには組み立ての道具が無い (tools/ は openjtalk_tts.py だけ。Windows で Drive の写しの
        % テストをして発覚) ので、組み立て済みの pwa/ (Drive の一番上。リポジトリなら docs/pwa) を写す。見本の .aslpres は除く
        src = fullfile(root, "pwa"); if ~isfolder(src), src = fullfile(root, "docs", "pwa"); end
        if ~isfolder(src), error("asl:noPwa", "共通のビューワー (PWA) がありません: %s (tools/buildPwa で作るか、pwa/ を置いてください)", src); end
        if ~isfolder(dst), mkdir(dst); end
        for f = dir(src)'
            if f.isdir || endsWith(f.name, ".aslpres"), continue; end
            copyfile(fullfile(f.folder, f.name), fullfile(dst, f.name));
            fileattrib(fullfile(dst, f.name), "+w");
        end
    end
end

% --- 一覧のページ ---
rows = strings(0, 1);
for c = cat
    rows(end+1, 1) = sprintf('<li><a href="viewer/?open=../talks/%s"><span class="t">%s</span><span class="m">%d 枚 · %s</span></a></li>', ...
        urlEncode(c.file), esc(c.title), c.nSlides, esc(c.created)); %#ok<AGROW>
end
rows = rows(:);
if isempty(rows), rows = "<li class=""none"">まだ発表がありません。asl.exportSite(..., Add=""x.aslpres"") で足します。</li>"; end
html = join([
    "<!DOCTYPE html>"
    "<html lang=""ja"">"
    "<head>"
    "<meta charset=""utf-8"">"
    "<meta name=""viewport"" content=""width=device-width, initial-scale=1"">"
    "<title>" + esc(opts.SiteTitle) + "</title>"
    "<link rel=""icon"" href=""viewer/icon-192.png"">"
    "<style>"
    "html, body { min-height: 100%; } body { margin: 0; background: #0f1a14; color: #eef3f0; font-family: ""Yu Gothic UI"", ""Meiryo"", ""Noto Sans CJK JP"", ""Hiragino Sans"", sans-serif; }"
    ".wrap { max-width: 760px; margin: 0 auto; padding: 36px 20px; }"
    "h1 { font-size: 26px; margin: 0 0 4px; display: flex; align-items: center; gap: 12px; }"
    "h1 img { height: 44px; }"
    ".sub { color: #a9c2b5; margin: 0 0 22px; font-size: 14px; }"
    "ul { list-style: none; padding: 0; margin: 0; }"
    "li a { display: flex; justify-content: space-between; align-items: baseline; gap: 12px; padding: 14px 18px; margin: 8px 0; border-radius: 12px;"
    "       background: #16261e; border: 1px solid #2d4a3b; color: #eef3f0; text-decoration: none; }"
    "li a:hover { background: #1c3327; border-color: #5fd39a; }"
    "li .t { font-size: 18px; } li .m { color: #a9c2b5; font-size: 13px; white-space: nowrap; }"
    "li.none { color: #a9c2b5; padding: 14px 18px; }"
    ".foot { margin-top: 26px; color: #7f9a8c; font-size: 12px; line-height: 1.6; }"
    "</style>"
    "</head>"
    "<body>"
    "<div class=""wrap"">"
    "<h1><img src=""viewer/icon-192.png"" alt="""">" + esc(opts.SiteTitle) + "</h1>"
    "<p class=""sub"">選ぶとビューワーが開きます。クリック / → / Space で次へ、F か右上の ⛶ で全画面。</p>"
    "<ul>"
    rows
    "</ul>"
    "<p class=""foot"">ビューワーは <a href=""viewer/"" style=""color:#5fd39a"">viewer/</a>（AnimatedSlide の PWA）。すべてブラウザの中だけで動き、ファイルはどこにも送られません。<br>"
    "発表のファイル (.aslpres) を手元に持っているときは、viewer/ を開いてドロップしても見られます。</p>"
    "</div>"
    "</body>"
    "</html>"], newline);
out = fullfile(siteDir, "index.html");
fid = fopen(out, "w", "n", "UTF-8"); fprintf(fid, "%s", html); fclose(fid);
fprintf("一覧を書きました: %s (%d 件)\n", out, numel(cat));
end

function man = readManifest(aslpres)
man = struct();
tmp = fullfile(tempdir, "asl-man-" + string(datetime("now", Format="HHmmssSSS")));
try
    mkdir(tmp);
    unzip(aslpres, tmp);
    f = fullfile(tmp, "manifest.json");
    if isfile(f), man = jsondecode(asl.readText(f)); end
catch
end
if isfolder(tmp), rmdir(tmp, "s"); end
end

function s = esc(s)
s = replace(string(s), ["&", "<", ">", """"], ["&amp;", "&lt;", "&gt;", "&quot;"]);
end

function s = urlEncode(s)
s = string(urlencode(char(s)));
s = replace(s, "+", "%20");
end
