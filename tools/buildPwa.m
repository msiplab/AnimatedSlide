function outDir = buildPwa(outDir)
% BUILDPWA  ブラウザだけで .aslpres を開ける PWA (インストールできるページ) を docs/pwa/ に組み立てる
%
%   buildPwa                 % docs/pwa/ に書く (GitHub Pages で docs/ を公開すると …/pwa/ で開ける)
%   buildPwa("/srv/www/asl")
%
%   中身: asl.webScripts のビューワー (viewer.css / viewer.js / asl-char.js / asl-narr.js / asl-input.js と plugins/<id>/) + web/pwa/ の
%   開く画面 (pwa.js / pwa.css) + manifest.webmanifest + sw.js + ロゴから作ったアイコン。
%   index.html は web/index.html に「開く画面」を足して作る (ページの構造を 2 か所に持たない)。
%   試すには http で配る必要がある (file:// では service worker が動かない):
%       cd docs/pwa && python3 -m http.server 8000   →  http://localhost:8000/?open=demo.aslpres

arguments
    outDir string = ""
end
root = fileparts(fileparts(mfilename("fullpath")));
if strlength(outDir) == 0, outDir = fullfile(root, "docs", "pwa"); end
run(fullfile(root, "aslSetup.m"));
webDir = fullfile(root, "web"); pwaDir = fullfile(webDir, "pwa");
if ~isfolder(outDir), mkdir(outDir); end
v = regexprep(asl.version(), '[^\w\.\-]', '_') + "-" + string(datetime("now", Format="yyyyMMddHHmm"));   % 組み立てた時刻も入れる (版が同じでも殻のキャッシュを入れ替える)

% ビューワー本体と PWA の部品
[js, css] = asl.webScripts();                      % 組み込みのプラグインの JS も (PWA は組み込みだけ動かす)
if isfolder(fullfile(outDir, "plugins")), rmdir(fullfile(outDir, "plugins"), "s"); end
for f = [css; js]'
    dst = fullfile(outDir, f.rel);
    if ~isfolder(fileparts(dst)), mkdir(fileparts(dst)); end
    copyfile(f.src, dst);
end
for nm = ["tool.html", "tool.js"]                              % 修了証の鍵と集計 (講師用。…/pwa/plugins/course/tool.html)
    copyfile(fullfile(asl.appRoot(), "plugins", "course", nm), fullfile(outDir, "plugins", "course", nm));
end
for old = ["asl-chart.js", "asl-cast.js"]                     % 0.9.0 / 0.10.0 で plugins/<id>/page.js に移った
    if isfile(fullfile(outDir, old)), delete(fullfile(outDir, old)); end
end
for nm = ["pwa.js", "pwa.css", "manifest.webmanifest"], copyfile(fullfile(pwaDir, nm), fullfile(outDir, nm)); end
copyfile(fullfile(slc.coreRoot(), "resources", "slc-sign.html"), fullfile(outDir, "slc-sign.html"));   % 署名を確かめるページ (…/pwa/slc-sign.html。SlideCore と同じもの)
sw = string(asl.readText(fullfile(pwaDir, "sw.js")));
page = strjoin(string(arrayfun(@(f) jsonencode(char("./" + f.rel)), [css; js], UniformOutput=false)), ", ");
writeText(fullfile(outDir, "sw.js"), replace(replace(sw, "__VERSION__", v), "__PAGE__", page));

% index.html = web/index.html + 開く画面
html = asl.pageHtml(string(asl.readText(fullfile(webDir, "index.html"))));
head = join(string({
    '<link rel="manifest" href="manifest.webmanifest">'
    '<meta name="theme-color" content="#008855">'
    '<meta name="viewport" content="width=device-width, initial-scale=1">'
    '<link rel="icon" href="icon-192.png">'
    '<link rel="stylesheet" href="pwa.css">'
    '<script>window.ASL_DEFER = true;</script>'}), newline);
html = replace(html, '<link rel="stylesheet" href="viewer.css">', string('<link rel="stylesheet" href="viewer.css">') + newline + head);
open = join(string({
    '<div id="open">'
    '  <div class="panel">'
    '    <img class="logo" src="icon-192.png" alt="">'
    '    <h1>AnimatedSlide ビューワー</h1>'
    '    <p class="sub">発表のファイル (.aslpres) をここにドロップするか、選んでください</p>'
    '    <div class="big">📦 ここにドロップ</div>'
    '    <button id="openPick">ファイルを選ぶ…</button>'
    '    <input id="openInput" type="file" accept=".aslpres,application/zip,application/x-aslpres">'
    '    <div class="url"><input id="openUrl" placeholder="または .aslpres の URL"><button id="openUrlBtn">開く</button></div>'
    '    <div id="openStatus" class="st"></div>'
    '    <div class="foot">クリック / → / Space で次へ、← で前へ、<b>F か右上の ⛶ で全画面</b> (Esc で戻る)、O で別のファイルを開く。<br>'
    '      すべてこのブラウザの中だけで動きます (ファイルはどこにも送られません)。'
    '      このページは AnimatedSlide (MSIP Lab, 新潟大学) の一部です。</div>'
    '  </div>'
    '</div>'
    '<button id="fsBtn" title="全画面 (F)。Esc で戻る">⛶</button>'}), newline);
html = replace(html, '<div id="root">', open + newline + string('<div id="root">'));
html = replace(html, '<script src="asl-input.js"></script>', string('<script src="asl-input.js"></script>') + newline + string('<script src="pwa.js"></script>'));
html = replace(html, "<title>AnimatedSlide</title>", "<title>AnimatedSlide ビューワー</title>");
writeText(fullfile(outDir, "index.html"), html);

% アイコン (ロゴを正方形に収める)
[im, ~, a] = imread(asl.logoFile());
im = im2double(im);
if isempty(a), a = ones(size(im, 1), size(im, 2)); else, a = im2double(a); end
for sz = [192 512]
    pad = round(sz * 0.08); inner = sz - 2 * pad;
    s = inner / max(size(im, 1), size(im, 2));
    r = imresize(im, s); ra = imresize(a, s);
    canvas = ones(sz, sz, 3); alpha = zeros(sz, sz);
    y0 = pad + floor((inner - size(r, 1)) / 2); x0 = pad + floor((inner - size(r, 2)) / 2);
    ys = y0 + (1:size(r, 1)); xs = x0 + (1:size(r, 2));
    canvas(ys, xs, :) = r .* ra + canvas(ys, xs, :) .* (1 - ra);
    alpha(:) = 1;                                      % 白地 (インストール時の見た目がそろう)
    imwrite(im2uint8(canvas), fullfile(outDir, sprintf("icon-%d.png", sz)), Alpha=alpha);
end
fprintf("PWA を書きました: %s\n", outDir);
end

function writeText(file, txt)
fid = fopen(file, "w", "n", "UTF-8");
fprintf(fid, "%s", txt);
fclose(fid);
end
