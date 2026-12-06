function [mp4, html, msgs] = makeVideo(cfg, S, T, opts)
% MAKEVIDEO  代理モード (キャラクターが全部読む) で最後まで自動で上演し、画面を録って MP4 にする
%
%   [mp4, html, msgs] = asl.makeVideo(cfg, S, T)
%   [mp4, html, msgs] = asl.makeVideo(cfg, S, T, Progress=@(k, n, what) …, Imgs=imgs)
%
%   アプリの［🎬 発表を録画する］と docs/tutorial/makeTutorialVideo が呼ぶ (同じ結果になる)。
%   設定は変えない: 録画のあいだだけ mainVoice = "synth" (吹き込みならそのまま)・narrationAuto = true・recordSession = false にした写しで、
%   <出力先>/viewer_video に書き出してから録る (発表用の <出力先>/viewer はそのまま)。
%   できるもの: <出力先>/<名前>.mp4 (名前は asl.distName。設定の［題名］か PDF の名前)。
%   cfg.recordHtml なら、同じ代理モードの 1 ファイルの HTML <出力先>/<名前>.html も (声は cfg.distMp3 なら MP3)。
%   大きさ・fps・上限は cfg.record* (設定の「記録と配布」)。

arguments
    cfg struct
    S table
    T table
    opts.Progress = []
    opts.Imgs string = strings(0, 1)
end
c = cfg;
if string(asl.getf(c, "mainVoice", "live")) ~= "takes", c.mainVoice = "synth"; end   % 動画 = メインの声で最後まで自動で読む (吹き込みならその声、ほかは音声合成)
c.narrationAuto = true;
c.recordSession = false;                             % 自動上演なので発表のイベントは記録しない
viewerDir = fullfile(cfg.outDir, "viewer_video");
args = {};
if ~isempty(opts.Progress), args = [args, {"Progress", opts.Progress}]; end
if ~isempty(opts.Imgs), args = [args, {"Imgs", opts.Imgs}]; end
[~, msgs] = asl.exportViewer(c, S, T, viewerDir, args{:});
[name, title] = asl.distName(cfg);
mp4 = asl.recordPresentation(viewerDir, c, fullfile(cfg.outDir, name + ".mp4"));
html = "";
setenv("ASL_FFMPEG", asl.getf(cfg, "ffmpeg", "ffmpeg"));   % 1 ファイルの HTML の MP3 化が使う ffmpeg (設定の［ffmpeg のパス］)
if cfg.recordHtml
    html = asl.exportStandalone(viewerDir, fullfile(cfg.outDir, name + ".html"), Single=true, Title=title, Mp3=cfg.distMp3);
end
end
