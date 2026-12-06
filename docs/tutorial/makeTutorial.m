function [cfg, viewerDir] = makeTutorial(opts)
% MAKETUTORIAL  初心者向けマニュアル (animatedslide-tutorial.tex) を組版し、発表の素材を書き出す
%
%   makeTutorial                   % 組版 → 書き出し → 発表窓を開く
%   makeTutorial(Open=false)       % 書き出しまで
%   [cfg, viewerDir] = makeTutorial(Dir="/tmp/x")   % 別の場所に書き出す (テスト用)
%   makeTutorial(Lang="en")        % 英語版 (animatedslide-tutorial-en.tex と -en_project.json)
%
%   セリフとキャラクターの演出は tex の \narration / \aslchar / \aslexpr / \aslsay / \aslcue に書いてある。
%   組版すると PDF に埋め込まれ、asl.readTexNarration が読み戻す。GUI を使わない流れの手本。
%   設定 (キャラクターの位置・大きさ・ロゴ・読み替え辞書など) は animatedslide-tutorial_project.json にある。
%   変えるときは、アプリで animatedslide-tutorial.tex を開き、キャラクターのタブ・設定タブで変えて［プロジェクトを保存］する
%   (このスクリプトには値を書かない)。相対パス (辞書) は JSON の場所から解決される。

arguments
    opts.Dir string = ""
    opts.Open logical = true
    opts.Fullscreen logical = true
    opts.Character string = ""
    opts.Lang string = "ja"
end
suffix = ""; if opts.Lang ~= "ja", suffix = "-" + opts.Lang; end      % 言語ごとの TeX・設定・出力先
here = string(fileparts(mfilename("fullpath")));
run(fullfile(fileparts(fileparts(here)), "aslSetup.m"));          % パス (AnimatedSlide と SlideCore)
tex = fullfile(here, "animatedslide-tutorial" + suffix + ".tex");
proj = fullfile(here, "animatedslide-tutorial" + suffix + "_project.json");
if ~isfile(proj)
    error("asl:noProject", "設定がありません: %s (アプリで animatedslide-tutorial.tex を開き、［プロジェクトを保存］で作ってください)", proj);
end
cfg = asl.loadProject(proj);
cfg.texFile = tex;                                     % 置き場所で決まるものだけここで
cfg.scriptFile = "";                                   % セリフは tex から (台本のファイルは使わない)
if strlength(opts.Character) > 0, cfg.character = opts.Character; end
if strlength(opts.Dir) > 0
    cfg.outDir = fullfile(opts.Dir, "animatedslide-tutorial" + suffix + "_out");
else
    cfg.outDir = fullfile(here, "animatedslide-tutorial" + suffix + "_out");
end
if ~isfolder(cfg.outDir), mkdir(cfg.outDir); end

fprintf("組版しています (LuaLaTeX)…\n"); t0 = tic;
cfg.pdfFile = asl.compileTex(tex);
n = pdfinfo(cfg.pdfFile).NumPages;
fprintf("PDF %d ページ (%.0f 秒)\n", n, toc(t0));
[S, T, ~, found] = asl.readTexNarration(cfg.pdfFile, n, slc.popplerTool(cfg, "pdfdetach"));   % アプリと同じ (Windows で Xpdf の pdfdetach を拾わない)
if ~found, error("tex にセリフが埋め込まれていません (aslnarration.sty を読み込んで組版してください)。"); end
fprintf("セリフ %d 枚、@ 行 %d\n", height(S), height(T));
viewerDir = fullfile(cfg.outDir, "viewer");
t0 = tic;
[tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir, Progress=@(k, nn, what) progress(k, nn, what));
for m = msgs', fprintf("  注意: %s\n", m); end
fprintf("書き出し: %s (%d 枚、段階 %d。%.0f 秒)\n", viewerDir, numel(tl.slides), sum(cellfun(@(s) s.nSteps, tl.slides)), toc(t0));
if opts.Open
    P = asl.Presenter(viewerDir, cfg, Fullscreen=opts.Fullscreen);
    assignin("base", "tutorialPresenter", P);
    fprintf("発表窓を開きました (変数 tutorialPresenter)。→ / Space で送ります。\n");
end
end

function progress(k, n, what)
persistent last
if isempty(last) || ~strcmp(last, what), fprintf("%s\n", what); last = what; end
if n > 0 && k > 0 && mod(k, 5) == 0, fprintf("  %d / %d\n", k, n); end
end
