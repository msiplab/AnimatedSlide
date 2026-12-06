function dest = publishToMatlabDrive(dest, opts)
% PUBLISHTOMATLABDRIVE  利用者に必要なファイルだけを MATLAB Drive のフォルダへコピーする
%
%   addpath tools; publishToMatlabDrive                % 既定: <MATLAB Drive>/animatedslide
%   publishToMatlabDrive("C:\Users\me\MATLAB Drive\animatedslide")
%   publishToMatlabDrive(tmp, Media=false)             % 動画・.aslpres・1 ファイルの HTML を除く (tools/buildApp・buildToolbox が使う)
%
%   コピーするもの (アプリの動作に要るもの):
%     AnimatedSlideApp.m, aslSetup.m, aslViewer.m, +asl/, plugins/, web/ (pwa/ を除く), characters/, resources/, latex/,
%     samples/ (生成物 *_out を除く), templates/ (ひな形の tex・md・latexmkrc), tests/,
%     MANUAL.md, README.md, CHANGELOG.md, CREDITS.md,
%     一番上に チュートリアルの PDF (AnimatedSlide入門.pdf)・動画 (AnimatedSlide入門.mp4。makeTutorialVideo)・
%     マニュアルの PDF (AnimatedSlideユーザーマニュアル.pdf)・チュートリアルのコンテンツファイル (AnimatedSlide入門.aslpres)・
%     ブラウザで開く 1 ファイルの HTML (AnimatedSlide入門.html。ダブルクリックで開く。asl.exportStandalone の Single + Mp3)、
%     英語版の Introduction to AnimatedSlide.pdf / .mp4 / .html / .aslpres (animatedslide-tutorial-en.tex。並べて置く。0.17.0)、
%     pwa/ (ブラウザだけのビューワー) ※あるものだけ、
%     SlideCore/ (共通の部品 +slc・latex・tools・resources を同梱。aslSetup が見つける)
%   コピーしないもの: VoicedSlide (0.7.0 から要らない), CLAUDE.md (開発者向け), tools/ のキャラクター生成や組み立ての道具, web/pwa/ (組み立て前の部品),
%     docs/ の tex と組版の中間ファイル, dist/, .git
%
%   コピー先のフォルダは作り直す (消えたファイルが残らないように)。ただしコピー先の直下にある利用者のファイル
%   (PDF・台本・出力フォルダなど) には触れない。
%   共有するときは MATLAB Drive Online でこのフォルダを「閲覧のみ」で共有し、利用者には自分の MATLAB Drive に
%   コピーして使ってもらう (次の更新で上書きされるため)。使い方: MATLAB でそのフォルダに移動 → aslSetup → AnimatedSlideApp。

arguments
    dest string = ""
    opts.Media logical = true                         % 入門の動画・.aslpres・1 ファイルの HTML も写す (大きい)
end
if strlength(dest) == 0
    if ispc
        base = fullfile(getenv("USERPROFILE"), "MATLAB Drive");
    else
        base = fullfile(getenv("HOME"), "MATLAB-Drive");
        if ~isfolder(base), base = fullfile(getenv("HOME"), "MATLAB Drive"); end
    end
    dest = fullfile(base, string(slc.addonSetting("AnimatedSlide", "driveFolder", "animatedslide")));   % 名前はアドオンの settings.json で変えられる
end
root = fileparts(fileparts(mfilename("fullpath")));
if ~isfolder(dest), mkdir(dest); end

% --- フォルダごと (作り直す) ---
for d = ["+asl", "plugins", "characters", "resources", "latex", "tests"]   % plugins/ = 組み込みのプラグイン (0.9.0)
    fresh(fullfile(root, d), fullfile(dest, d));
end
% templates/ (ひな形) は tex・md・latexmkrc だけ (組版の途中のファイルや PDF は写さない)
target = fullfile(dest, "templates"); if isfolder(target), rmdir(target, "s"); end; mkdir(target);
for f = [dir(fullfile(root, "templates", "*.tex")); dir(fullfile(root, "templates", "*.md")); dir(fullfile(root, "templates", "latexmkrc"))]'
    copyfile(fullfile(f.folder, f.name), fullfile(target, f.name));
end
% web/ は pwa/ (組み立て前の部品) を除く
target = fullfile(dest, "web"); if isfolder(target), rmdir(target, "s"); end; mkdir(target);
for f = dir(fullfile(root, "web"))'
    if f.isdir, continue; end
    copyfile(fullfile(f.folder, f.name), fullfile(target, f.name));
end
% samples/ は生成物 (*_out, *.pdf、demo_project.json 以外の *_project.json) を除く
target = fullfile(dest, "samples"); if isfolder(target), rmdir(target, "s"); end
for f = dir(fullfile(root, "samples", "**", "*"))'
    if f.isdir, continue; end
    rel = extractAfter(string(f.folder), strlength(fullfile(root, "samples")));
    if contains(rel, "_out") || endsWith(f.name, [".pdf", ".jsonl"]), continue; end
    if endsWith(f.name, "_project.json") && f.name ~= "demo_project.json", continue; end   % 見本の設定 (リポジトリに入れたもの) は配る
    out = fullfile(target, rel); if ~isfolder(out), mkdir(out); end
    copyfile(fullfile(f.folder, f.name), fullfile(out, f.name));
end
copyfile(fullfile(root, "docs", "PLUGINS.md"), fullfile(dest, "PLUGINS.md"));   % プラグインの作り方 (asl.newPlugin が案内する)
% tools/ は配らない (実行時に要る Python は SlideCore/tools/ にある)
target = fullfile(dest, "tools"); if isfolder(target), rmdir(target, "s"); end   % tools/openjtalk_tts.py は 0.18.0 から SlideCore (同梱の SlideCore/tools/) にある

% --- 共通の部品 SlideCore を同梱する (利用者はフォルダ 1 つで使える) ---
% 開発用の ../SlideCore (aslSetup が見つけたもの) から、動作に要るものだけを animatedslide/SlideCore に写す。
if isfolder(fullfile(dest, "deps")), rmdir(fullfile(dest, "deps"), "s"); end      % 前の版が置いた写しを消す
aslSetup(Quiet=true);
core = fileparts(fileparts(which("slc.version")));
target = fullfile(dest, "SlideCore");
if isfolder(target), rmdir(target, "s"); end
mkdir(target);
for d = ["+slc", "latex", "tools", "resources"]
    copyfile(fullfile(core, d), fullfile(target, d));
end
for f = ["README.md", "CHANGELOG.md", "LICENSE"]
    if isfile(fullfile(core, f)), copyfile(fullfile(core, f), fullfile(target, f)); end
end

% --- 単体のファイル ---
for f = ["AnimatedSlideApp.m", "aslSetup.m", "aslViewer.m", "MANUAL.md", "README.md", "CHANGELOG.md", "CREDITS.md", "LICENSE"]
    copyfile(fullfile(root, f), fullfile(dest, f));
end

% --- 文書 (あるものだけ)。一番上のフォルダに置く (docs/ は使わない) ---
docs = dest;
if isfolder(fullfile(dest, "docs")), rmdir(fullfile(dest, "docs"), "s"); end
tut = fullfile(root, "docs", "tutorial"); enOut = fullfile(tut, "animatedslide-tutorial-en_out");
items = [fullfile(tut, "animatedslide-tutorial.pdf"), ...
         fullfile(root, "docs", "manual", "animatedslide-manual.pdf"), ...
         fullfile(tut, "animatedslide-tutorial-en.pdf"), ...                              % 英語版 (日本語版と並べて置く)
         fullfile(root, "docs", "pwa", "demo.aslpres"), ...
         fullfile(tut, "animatedslide-tutorial_out", "AnimatedSlide入門.mp4"), ...
         fullfile(tut, "animatedslide-tutorial_out", "AnimatedSlide入門.html"), ...
         fullfile(enOut, "Introduction to AnimatedSlide.aslpres"), ...
         fullfile(enOut, "Introduction to AnimatedSlide.mp4"), ...
         fullfile(enOut, "Introduction to AnimatedSlide.html")];
names = ["AnimatedSlide入門.pdf", "AnimatedSlideユーザーマニュアル.pdf", "Introduction to AnimatedSlide.pdf", ...
         "AnimatedSlide入門.aslpres", "AnimatedSlide入門.mp4", "AnimatedSlide入門.html", ...
         "Introduction to AnimatedSlide.aslpres", "Introduction to AnimatedSlide.mp4", "Introduction to AnimatedSlide.html"];
if ~opts.Media, items = items(1:3); names = names(1:3); end   % PDF だけ
for i = 1:numel(items)
    if isfile(items(i)), copyfile(items(i), fullfile(docs, names(i))); else, fprintf("(無いので飛ばします: %s)\n", items(i)); end
end
if isfolder(fullfile(root, "docs", "pwa"))
    fresh(fullfile(root, "docs", "pwa"), fullfile(dest, "pwa"));
end

d = dir(fullfile(dest, "**", "*"));
d = d(~[d.isdir]);
fprintf("%d 個のファイル (%.1f MB) を %s にコピーしました。\n", numel(d), sum([d.bytes]) / 1e6, dest);
fprintf("使い方: MATLAB でこのフォルダに移動 → aslSetup → AnimatedSlideApp\n");
end

function fresh(src, dst)
% フォルダを作り直してコピー (消えたファイルが残らないように)
if isfolder(dst), rmdir(dst, "s"); end
copyfile(src, dst);
end
