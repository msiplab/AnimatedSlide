function out = makeTutorialVideo(opts)
% MAKETUTORIALVIDEO  チュートリアルを代理モード (エムシップが全部読む) で上演し、画面を録画して MP4 にする
%
%   addpath docs/tutorial; makeTutorialVideo     % docs/tutorial/animatedslide-tutorial_out/AnimatedSlide入門.mp4 と .html
%   makeTutorialVideo(Lang="en")                 % 英語版 (animatedslide-tutorial-en.tex と -en_project.json。声は Kokoro。出力は animatedslide-tutorial-en_out/)
%
%   アプリで animatedslide-tutorial.tex を開いて［🎬 発表を録画する］を押すのと同じ (どちらも asl.makeVideo)。
%   流れ: 組版 (asl.compileTex) → tex のセリフを読み戻す → 代理モードの写しで viewer_video に書き出し → asl.recordPresentation
%   (発表窓を開いて ffmpeg で録る。音は合成済みの WAV を時刻に置く) → 1 ファイルの HTML (ダブルクリックでエムシップが読む)。
%   設定 (題名「AnimatedSlide入門」・キャラクターの位置・辞書・間合い・録画の大きさ・HTML の MP3 化・音声と字幕の言語など) は
%   animatedslide-tutorial_project.json にある (アプリで tex を開いて変え、［プロジェクトを保存］。このスクリプトには値を書かない)。
%   英語版は、アプリで［音声の言語］と［題名］を変えて［🎬 発表を録画する］。
%   数分かかる (読み上げの実時間)。ffmpeg と、Linux では xwininfo が要る。
%   できた動画の声の表示は左下に出る (asl.ttsCredit)。公開するときは CREDITS.md の表示 (Mei を使ったとき) を添える。

arguments
    opts.Lang string = "ja"
end
here = string(fileparts(mfilename("fullpath")));
root = fileparts(fileparts(here));
suffix = ""; if opts.Lang ~= "ja", suffix = "-" + opts.Lang; end      % 言語ごとの TeX・設定・出力先 (値は JSON。アプリで TeX を開くと同じ JSON が読まれる)
run(fullfile(root, "aslSetup.m"));
proj = fullfile(here, "animatedslide-tutorial" + suffix + "_project.json");
if ~isfile(proj)
    error("asl:noProject", "設定がありません: %s (アプリで animatedslide-tutorial.tex を開き、［プロジェクトを保存］で作ってください)", proj);
end
cfg = asl.loadProject(proj);
cfg.texFile = fullfile(here, "animatedslide-tutorial" + suffix + ".tex");     % 置き場所で決まるものだけここで (アプリの setPdf と同じ)
cfg.scriptFile = "";
cfg.outDir = fullfile(here, "animatedslide-tutorial" + suffix + "_out");
if ~isfolder(cfg.outDir), mkdir(cfg.outDir); end
cfg.pdfFile = asl.compileTex(cfg.texFile);
n = pdfinfo(cfg.pdfFile).NumPages;
[S, T, ~, found] = asl.readTexNarration(cfg.pdfFile, n, slc.popplerTool(cfg, "pdfdetach"));
if ~found, error("tex にセリフが埋め込まれていません (aslnarration.sty を読み込んで組版してください)。"); end
[out, html, msgs] = asl.makeVideo(cfg, S, T, Progress=@(k, nn, what) fprintf("  %s %d/%d\n", what, k, nn));
for m = msgs', fprintf("  注意: %s\n", m); end
if strlength(html) > 0, d = dir(html); fprintf("1 ファイルの HTML: %s (%.1f MB)\n", html, d.bytes / 1e6); end
end
