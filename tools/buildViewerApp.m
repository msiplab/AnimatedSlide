function results = buildViewerApp(outDir)
% BUILDVIEWERAPP  専用ビューワー (aslViewer) を MATLAB Compiler で単独アプリにする
%
%   buildViewerApp                      % dist/viewer-app/ に作る
%   buildViewerApp("/path/to/out")
%
%   できるもの (Windows: AnimatedSlideViewer.exe、Linux: AnimatedSlideViewer と run_AnimatedSlideViewer.sh)。
%   MATLAB の無い PC では、同じ版の MATLAB Runtime が要る (結果の readme.txt に書かれる)。
%   .aslpres を引数に渡すか、起動してから選ぶ。ページと素材は .aslpres の中にあるので、web/ は同梱しない。
%   相棒 (chat)・マイク・Ollama は含まない。

arguments
    outDir string = ""
end
root = fileparts(fileparts(mfilename("fullpath")));
if strlength(outDir) == 0, outDir = fullfile(root, "dist", "viewer-app"); end
run(fullfile(root, "aslSetup.m"));
if isempty(ver("compiler")) || ~license("test", "Compiler"), error("MATLAB Compiler (製品とライセンス) がありません。アドオン エクスプローラーで入れてください。"); end

opts = compiler.build.StandaloneApplicationOptions(fullfile(root, "aslViewer.m"), ...
    ExecutableName="AnimatedSlideViewer", ...
    ExecutableVersion=regexprep(extractBefore(asl.version(), " "), '[^\d\.]', ''), ...
    OutputDir=outDir, ...
    AdditionalFiles=fullfile(root, "resources", "logomsiplab.png"), ...   % 窓のアイコン (asl.logoFile)
    AutoDetectDataFiles=true, ...
    TreatInputsAsNumeric=false, ...
    Verbose="on");
fprintf("MATLAB Compiler で組み立てています (数分かかります): %s\n", outDir);
results = compiler.build.standaloneApplication(opts);
fprintf("できました: %s\n", strjoin(string(results.Files), newline + "  "));
end
