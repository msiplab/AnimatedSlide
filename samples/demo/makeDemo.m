function [cfg, viewerDir] = makeDemo(opts)
% MAKEDEMO  見本のプレゼン (PDF 5 枚 + 台本) を作り、ビューワーの素材を書き出す
%
%   makeDemo                      % samples/demo/demo.pdf と demo_out/viewer を作り、発表窓を開く
%   makeDemo(Open=false)          % 書き出しだけ
%   [cfg, viewerDir] = makeDemo(Dir="/tmp/x")   % 別の場所に作る (テスト用)
%
%   PDF は exportgraphics で作る (LaTeX は要らない)。台本 demo_script.md は AnimatedSlide の @ 行の見本。
%   GUI を使わずに asl.readScript → asl.exportViewer → asl.Presenter を通す (CLI の流れの手本)。
%   設定は demo_project.json にある (アプリで demo.pdf を開くと同じ JSON が読まれる。変えるときはアプリの画面で変えて
%   ［プロジェクトを保存］。このスクリプトには値を書かない)。決めるのは置き場所だけ。

arguments
    opts.Dir string = string(fileparts(mfilename("fullpath")))
    opts.Open logical = true
    opts.Fullscreen logical = false
end
run(fullfile(fileparts(fileparts(fileparts(mfilename("fullpath")))), "aslSetup.m"));   % パス (AnimatedSlide と SlideCore)
d = opts.Dir;
if ~isfolder(d), mkdir(d); end
pdf = fullfile(d, "demo.pdf");
if ~isfile(pdf), makePdf(pdf); end

script = fullfile(d, "demo_script.md");
src = fullfile(fileparts(mfilename("fullpath")), "demo_script.md");
if ~isfile(script) && isfile(src), copyfile(src, script); fileattrib(script, "+w"); end   % ツールボックスで入れた見本は読み取り専用のことがある
if ~isfile(script), writeScript(script); end
csv = fullfile(d, "sweep.csv");                                      % スライド 4 の @chart のデータ (台本と同じフォルダから探される)
csvSrc = fullfile(fileparts(mfilename("fullpath")), "sweep.csv");
if ~isfile(csv) && isfile(csvSrc), copyfile(csvSrc, csv); fileattrib(csv, "+w"); end
if ~isfile(csv), writeCsv(csv); end

proj = fullfile(fileparts(mfilename("fullpath")), "demo_project.json");
if ~isfile(proj)
    error("asl:noProject", "設定がありません: %s (アプリで demo.pdf を開き、［プロジェクトを保存］で作ってください)", proj);
end
cfg = asl.loadProject(proj);
cfg.pdfFile = pdf;                                 % 置き場所で決まるものだけここで (アプリの setPdf と同じ)
cfg.scriptFile = script;
cfg.outDir = fullfile(d, "demo_out");
if ~isfolder(cfg.outDir), mkdir(cfg.outDir); end

[S, T] = asl.readScript(cfg.scriptFile, pdfinfo(pdf).NumPages, cfg.outDir);
viewerDir = fullfile(cfg.outDir, "viewer");
[tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir, Progress=@(k, n, what) fprintf("%s (%d/%d)\n", what, k, n));
fprintf("書き出し: %s (%d 枚)\n", viewerDir, numel(tl.slides));
for m = msgs', fprintf("  注意: %s\n", m); end
if opts.Open
    P = asl.Presenter(viewerDir, cfg, Fullscreen=opts.Fullscreen);
    assignin("base", "demoPresenter", P);
    fprintf("発表窓を開きました (変数 demoPresenter)。→ / Space で送ります。\n");
end
end

function makePdf(pdf)
titles = ["AnimatedSlide のデモ", "画像復元の考え方", "ウェーブレット変換", "実験結果", "まとめ"];
bodies = { ["スライドとキャラクターが同じ画面で動きます"; "発表者がキーで送ります"; "セリフの [*語] がポインタの段階になります"];
           ["観測モデル: y = Hx + n"; "正則化で解を安定にする"; "疎性の事前知識を使う"];
           ["多重解像度の表現"; "細かい係数は雑音"; "しきい値処理で雑音を落とす"];
           ["PSNR と SSIM で評価"; "σ を変えて比べる"; "提案法が高い PSNR"];
           ["キャラクターが相棒になる"; "グラフが段階的に出る"; "ご清聴ありがとうございました"] };
if isfile(pdf), delete(pdf); end
for k = 1:numel(titles)
    f = figure(Visible="off", Units="pixels", Position=[0 0 960 720], Color="w");   % 4:3 (16:9 の画面では左右に黒帯ができ、キャラクターと左右の矢印が入る)
    ax = axes(f, Position=[0 0 1 1], XLim=[0 1], YLim=[0 1], Visible="off");
    hold(ax, "on");
    rectangle(ax, Position=[0 0.86 1 0.14], FaceColor=[0 0.533 0.333], EdgeColor="none");
    text(ax, 0.04, 0.93, titles(k), FontSize=30, FontWeight="bold", Color="w", Interpreter="none", FontName="Noto Sans CJK JP");
    for i = 1:numel(bodies{k})
        text(ax, 0.08, 0.72 - 0.17 * (i - 1), "• " + bodies{k}(i), FontSize=22, Interpreter="none", FontName="Noto Sans CJK JP");
    end
    text(ax, 0.96, 0.04, sprintf("%d / %d", k, numel(titles)), FontSize=12, HorizontalAlignment="right", Color=[0.4 0.4 0.4]);
    exportgraphics(f, pdf, Append=k > 1, ContentType="vector", BackgroundColor="w");
    close(f);
end
end

function writeScript(file)
md = [
"# slide 1"
"@char msip"
"@say こんにちは。今日はよろしくお願いします。 mode=both"
"これは AnimatedSlide のデモです。[*スライドとキャラクター]が同じ画面で動き、[*発表者がキーで送ります]。"
"@cue mark:1 expr=happy act=wave"
""
"# slide 2"
"@expr thinking"
"画像復元では、[*観測モデル]を立ててから、[*正則化]で解を安定にします。"
"@cue mark:2 say=""ここが肝心です"" expr=surprised"
""
"# slide 3"
"ウェーブレット変換は[*多重解像度の表現]です。[*しきい値処理]で雑音を落とします。"
""
"# slide 4"
"[*PSNR と SSIM]で評価し、[*σ を変えて]比べます。"
"@chart id=psnr kind=line data=sweep.csv x=sigma y=提案法,従来法 build=series from=1 at=0.52,0.30,0.44,0.55 xlabel=σ ylabel=PSNR title=""PSNR vs σ"""
"@cue step:3 act=nod say=""提案法が高いですね"""
""
"# slide 5"
"@say ありがとうございました！ mode=bubble"
"まとめです。[*-]"
];
fid = fopen(file, "w", "n", "UTF-8");
fprintf(fid, "%s", strjoin(md, newline));
fclose(fid);
end

function writeCsv(file)
rows = ["sigma,提案法,従来法"; "5,38.2,36.9"; "10,34.6,32.8"; "15,32.4,30.3"; "20,30.9,28.6"; "25,29.7,27.3"; "30,28.7,26.2"];
fid = fopen(file, "w", "n", "UTF-8");
fprintf(fid, "%s\n", rows);
fclose(fid);
end
