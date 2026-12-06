function outDir = buildApp(outDir, opts)
% BUILDAPP  AnimatedSlide のアプリ全体を MATLAB Compiler で単独アプリにする (MATLAB を持たない人向け)
%
%   addpath tools; buildApp                  % dist/app-<win64|glnxa64>/ に作る (インストーラーも)
%   buildApp(outDir, Installer=false)        % exe だけ (試すとき。数分速い)
%
%   できるもの (outDir の中):
%     installer/  … AnimatedSlideInstaller (MATLAB Runtime をネットから入れてアプリを入れる。利用者にはこれを渡す)
%     app/        … AnimatedSlide.exe (Linux は AnimatedSlide と run_AnimatedSlide.sh)。Runtime を入れてある PC ならこれだけで動く
%     templates/、はじめに.txt、LICENSE、CREDITS.md、マニュアルと入門の PDF (AnimatedSlideユーザーマニュアル.pdf・AnimatedSlide入門.pdf・
%     Introduction to AnimatedSlide.pdf。docs/manual・docs/tutorial で組版してあるときだけ)
%   MATLAB Compiler はその OS のものしか作れないので、Windows 版は Windows で、Linux 版は Linux で作る。
%   できたものは MATLAB Drive の slidetools/windows/AnimatedSlide/ (Linux は linux/AnimatedSlide/) に置く。
%   中身は publishToMatlabDrive(…, Media=false) の写し (SlideCore も) を一時フォルダに作ってから固める
%   (何を入れるかは publishToMatlabDrive の 1 か所で決める)。
%   単独アプリでできないこと: 利用者の MATLAB のコードのプラグイン、@chart fn= の利用者の関数。
%   外部のツール (Poppler・ffmpeg・whisper.cpp・Ollama・TeX) は MATLAB 版と同じく、その PC に入れたものを呼ぶ。

arguments
    outDir string = ""
    opts.Installer logical = true
end
root = fileparts(fileparts(mfilename("fullpath")));
if strlength(outDir) == 0, outDir = fullfile(root, "dist", "app-" + computer("arch")); end
if isempty(ver("compiler")) || ~license("test", "Compiler"), error("MATLAB Compiler (製品とライセンス) がありません。アドオン エクスプローラーで入れてください。"); end
run(fullfile(root, "aslSetup.m"));
appVer = regexprep(extractBefore(asl.version(), " "), '[^\d\.]', '');

% --- 写しを作る (SlideCore も同梱)。依存の解析が写しの方を見るよう、パスの先頭に置く ---
stage = fullfile(tempdir, "asl-app-stage");
if isfolder(stage), rmdir(stage, "s"); end
publishToMatlabDrive(stage, Media=false);
copyfile(fullfile(root, "tools", "aslAppMain.m"), fullfile(stage, "aslAppMain.m"));
oldPath = path; restore = onCleanup(@() path(oldPath));
addpath(stage, fullfile(stage, "SlideCore"));

% 名前で呼ばれるクラス (plugins/<id>/ の asl.Plugin) やページ・素材は依存の解析で見つからないので、フォルダごと渡す
add = ["web", "plugins", "characters", "resources", "latex", "tools", "pwa", "MANUAL.md", "LICENSE", "CREDITS.md", ...
       fullfile("SlideCore", ["latex", "tools", "resources", "LICENSE"]), fullfile("SlideCore", "+slc", "winrtTts.ps1")];
add = fullfile(stage, add);
add = add(isfolder(add) | isfile(add));
if isfolder(fullfile(outDir, "app")), rmdir(fullfile(outDir, "app"), "s"); end
o = compiler.build.StandaloneApplicationOptions(fullfile(stage, "aslAppMain.m"), ...
    ExecutableName="AnimatedSlide", ExecutableVersion=appVer, ...
    ExecutableIcon=fullfile(stage, "resources", "logomsiplab.png"), ...
    OutputDir=fullfile(outDir, "app"), AdditionalFiles=add, ...
    AutoDetectDataFiles=true, TreatInputsAsNumeric=false, Verbose="off");
fprintf("MATLAB Compiler で組み立てています (数分かかります): %s\n", outDir);
if ispc
    % Windows はコンソールの窓を出さない形にし、MATLAB Runtime が立ち上がるまで起動画面を出す
    % (起動に時間がかかるため。その後はアプリの窓の slc.startCover)
    o.ExecutableSplashScreen = slc.splashImage(fullfile(stage, "splash.png"), App="AnimatedSlide", Version=appVer, ...
        Logo=fullfile(stage, "resources", "logomsiplab.png"));
    results = compiler.build.standaloneWindowsApplication(o);
else
    results = compiler.build.standaloneApplication(o);
end

% --- 横に置くもの (利用者が開く・写す) ---
copyfile(fullfile(stage, "templates"), fullfile(outDir, "templates"));
for f = ["AnimatedSlideユーザーマニュアル.pdf", "AnimatedSlide入門.pdf", "Introduction to AnimatedSlide.pdf", "LICENSE", "CREDITS.md"]   % 英語版の入門も (0.17.0)
    if isfile(fullfile(stage, f)), copyfile(fullfile(stage, f), fullfile(outDir, f)); end
end
writeReadme(fullfile(outDir, "はじめに.txt"), appVer);

if opts.Installer
    p = compiler.package.InstallerOptions(results, ...
        InstallerName="AnimatedSlideInstaller", ApplicationName="AnimatedSlide", Version=appVer, ...
        AuthorName="Shogo MURAMATSU", AuthorCompany="MSIP Lab, Niigata University", ...
        Summary="PDF のスライドと台本から、キャラクターとグラフを重ねたライブ発表のビューワーを作る", ...
        InstallerIcon=fullfile(stage, "resources", "logomsiplab.png"), ...
        RuntimeDelivery="web", OutputDir=fullfile(outDir, "installer"));
    fprintf("インストーラーを作っています: %s\n", p.OutputDir);
    compiler.package.installer(results, Options=p);
end
fprintf("できました: %s\n", outDir);
end

function writeReadme(file, appVer)
% MATLAB Drive の共有リンクは公開のリポジトリに入れないので、この PC の設定から読む。
% 共有フォルダのリンク: アドオンの settings.json の {"AnimatedSlide": {"shareLink": "…"}} (slc.addonSetting)。
% なければ MATLAB の設定 setpref("AnimatedSlide", "shareLink", "…")。どちらもなければ書かない
link = string(slc.addonSetting("AnimatedSlide", "shareLink", string(getpref("AnimatedSlide", "shareLink", ""))));
tools = string(slc.addonSetting("AnimatedSlide", "toolsFolder", "slidetools"));   % 配る共有フォルダの名前 (アドオンの settings.json。無ければ仮の名前)
if strlength(link) > 0, share = "共有リンク: " + link; else, share = "(共有フォルダの場所は、配った人に聞いてください)"; end
t = [
"AnimatedSlide " + appVer + " (単独アプリ / standalone application)"
""
"MATLAB を持っていない人のための形です。MATLAB を持っている人は、ツールボックス AnimatedSlide-<版>.mltbx を使ってください"
"(https://github.com/msiplab/AnimatedSlide/releases か、共有フォルダ " + tools + " の toolbox/)。"
share
""
"■ 入れ方"
"  installer/ の AnimatedSlideInstaller を実行します。MATLAB Runtime (無料) もネットから入ります。"
"  (Runtime がすでにある PC では、app/ の AnimatedSlide をそのまま実行できます)"
""
"■ 使い方"
"  AnimatedSlide入門.pdf と AnimatedSlideユーザーマニュアル.pdf (「入れ方」の節) を見てください。"
"  templates/ に、PDF に添える台本と beamer のひな形があります。"
"  Poppler (pdftoppm) が要ります。声・聞き取り・相棒は MATLAB 版と同じく、その PC に入れたツールを使います。"
""
"■ 単独アプリでできないこと"
"  MATLAB のコードのプラグイン、@chart fn= の MATLAB の関数 (どちらも MATLAB 版でだけ動きます)。"
""
"--- English ---"
"For users without MATLAB. Run installer/AnimatedSlideInstaller (it downloads the free MATLAB Runtime)."
"See the user manual (section ""入れ方""). Poppler (pdftoppm) is required."
"MATLAB-code plugins and @chart fn= are not available in the standalone application."
];
writelines(t, file, Encoding="UTF-8");
end
