function file = buildToolbox(outDir)
% BUILDTOOLBOX  AnimatedSlide を MATLAB のツールボックス (.mltbx) にする (MATLAB を持っている人向け)
%
%   addpath tools; buildToolbox            % dist/AnimatedSlide-<版>.mltbx
%   buildToolbox(outDir)
%
%   中身は publishToMatlabDrive(…, Media=false) の写し (SlideCore も同梱。チュートリアルとマニュアルの PDF も)。
%   利用者は .mltbx をダブルクリックで入れ (MATLAB の［アドオン］→［アドオンの管理］で版の確認・更新・削除)、
%   コマンド ウィンドウで AnimatedSlideApp と打つ。パスはインストールが足す (このフォルダと SlideCore/)。
%   識別子 (下の id) は変えない: 同じ id の新しい版を入れると、MATLAB が前の版を置き換える。
%   作るのは Linux 側。git には入れず、MATLAB Drive の slidetools/toolbox/ に置く (アプリの共有フォルダとは別)。

arguments
    outDir string = ""
end
id = "212c74bb-6f79-4ac8-b734-ed0c66a841d5";          % AnimatedSlide のツールボックスの識別子 (固定)
root = fileparts(fileparts(mfilename("fullpath")));
if strlength(outDir) == 0, outDir = fullfile(root, "dist"); end
if ~isfolder(outDir), mkdir(outDir); end
run(fullfile(root, "aslSetup.m"));
appVer = regexprep(extractBefore(asl.version(), " "), '[^\d\.]', '');

stage = fullfile(tempdir, "AnimatedSlide");           % フォルダの名前がインストール先の名前になる
if isfolder(stage), rmdir(stage, "s"); end
publishToMatlabDrive(stage, Media=false);

o = matlab.addons.toolbox.ToolboxOptions(stage, id, ...
    ToolboxName="AnimatedSlide", ToolboxVersion=appVer, ...
    Summary="PDF のスライドと台本から、キャラクター・吹き出し・グラフを重ねたライブ発表のビューワーを作る (MSIP Lab)", ...
    AuthorName="Shogo MURAMATSU", AuthorCompany="MSIP Lab, Niigata University", ...
    ToolboxImageFile=fullfile(stage, "resources", "logomsiplab.png"), ...
    ToolboxMatlabPath=[string(stage), fullfile(stage, "SlideCore")], ...
    OutputFile=fullfile(outDir, "AnimatedSlide-" + appVer + ".mltbx"));
o.Description = "使い方: コマンド ウィンドウで AnimatedSlideApp。入門の PDF とユーザーマニュアル (PDF) はインストール先のフォルダにあります " + ...
    "(MATLAB の［アドオン］→［アドオンの管理］→ AnimatedSlide の［…］→［フォルダーを開く］)。" + ...
    "Poppler (pdftoppm) と Text Analytics Toolbox (pdfinfo) が要ります。";
matlab.addons.toolbox.packageToolbox(o);
file = o.OutputFile;
d = dir(file);
fprintf("できました: %s (%.1f MB)\n", file, d.bytes / 1e6);
end
