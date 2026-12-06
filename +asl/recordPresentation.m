function out = recordPresentation(viewerDir, cfg, outFile, opts)
% RECORDPRESENTATION  メインの声で読む発表 (timeline の narrator = "character" / "takes") を自動で進めながら画面を録画し、MP4 にする
%
%   out = asl.recordPresentation(viewerDir, cfg, "talk.mp4")
%   out = asl.recordPresentation(viewerDir, cfg, "talk.mp4", Size=[1280 720], Fps=30, MaxSec=1800)   % 省けば cfg.recordWidth/Height/Fps/MaxSec (設定タブ)
%
%   仕組み: 発表窓を決まった大きさで開き、ffmpeg で画面のその部分を録る (Linux: x11grab、Windows: gdigrab。
%   この PC には音の出力が無くてもよい)。音は録らず、ページから届く「読み始めた」(narration / sayStart) の
%   イベントの時刻に合成済みの WAV を置いて音声トラックを作り、最後に ffmpeg で映像と合わせる。
%   代理モードで最後のスライドまで読み終える (narration の phase="done") と止まる。
%   ffmpeg は背景で起動し (Linux: &、Windows: Start-Process)、止めるときは Linux は SIGINT、Windows は taskkill
%   (中間ファイルは mkv にして、途中で切れても読めるようにする)。この MATLAB には Java が無い。
%
%   必要: ffmpeg、cfg.narrator == "character" で書き出した viewer。Linux では xwininfo (x11-utils)。
%
%   録画の間 (0.21.4。キー入力を奪わず、録画中であることが見えるように):
%   発表窓は最前面に置くが、入力は奪わない (前は 2 秒ごとに手前に出し直していて、打ったキーが発表窓のショートカットになった)。
%   発表窓はキー・クリック・ホイールを受け付けない (Esc だけ「録画を止める」)。発表窓の外に「録画中」の小さな窓
%   (進み具合・残りの見込み・注意・［■ 録画を止める］) を出す。途中で止めても、そこまでの MP4 を作る。

arguments
    viewerDir string
    cfg struct
    outFile string
    opts.Size double = []              % [幅 高さ]。空なら cfg.recordWidth / recordHeight (設定タブ「記録と配布」)
    opts.Fps double = []               % 空なら cfg.recordFps
    opts.MaxSec double = []            % 空なら cfg.recordMaxSec
    opts.LeadSec double = 1.0          % 録り始めてから始めるまでの間
    opts.TailSec double = 2.0          % 読み終えてから止めるまでの間
    opts.Control logical = true        % 「録画中」の窓を出す (進み具合と［■ 録画を止める］)
end
if isempty(opts.Size), opts.Size = [optField(cfg, "recordWidth", 1280), optField(cfg, "recordHeight", 720)]; end
if isempty(opts.Fps), opts.Fps = optField(cfg, "recordFps", 30); end
if isempty(opts.MaxSec), opts.MaxSec = optField(cfg, "recordMaxSec", 1800); end
opts.Size = opts.Size(:)' - mod(opts.Size(:)', 2);          % yuv420p は偶数
tl = jsondecode(asl.readText(fullfile(viewerDir, "timeline.json")));
if ~isfield(tl.config, "narrator") || ~ismember(string(tl.config.narrator), ["character", "takes"])
    error("asl:notNarrated", "メインの声が音声合成か吹き込み (timeline の narrator = ""character"" / ""takes"") で書き出した viewer が要ります (登場する人のタブの［メインの声］を変えて書き出し直してください)。");
end
ff = "ffmpeg"; if isfield(cfg, "ffmpeg") && strlength(cfg.ffmpeg) > 0, ff = string(cfg.ffmpeg); end   % 設定の［ffmpeg のパス］
[st, ~] = system(q(ff) + " -version"); if st ~= 0, error("asl:noFfmpeg", "ffmpeg が見つかりません (%s)。設定の「道具」で場所を指定してください。", ff); end
if ismac, error("asl:unsupported", "macOS の画面の録画はまだ対応していません (avfoundation)。"); end
outFile = slc.toAbs(outFile);
[outDir, outName] = fileparts(outFile);
if strlength(outDir) > 0 && ~isfolder(outDir), mkdir(outDir); end
tmpVideo = fullfile(asl.privateTmp(), "rec-" + regexprep(outName, '[^\w\-]', '_') + "-" + string(datetime("now", Format="HHmmss")) + ".mkv");   % 発表の音を含むので非公開のフォルダに
logFile = tmpVideo + ".log";
tmpAudio = tmpVideo + ".wav";
cTmp = onCleanup(@() deleteIfExists([tmpVideo, tmpAudio, logFile]));   % 途中で止まっても一時ファイルを残さない

% --- 発表窓を開く (全画面にせず、決まった大きさで) ---
% 後始末 (ffmpeg を止める・「録画中」の窓と発表窓を閉じる) は onCleanup に任せず、try / catch で自分で呼ぶ (cleanupAll)。
% 窓のコールバックに入れ子の関数を渡すと、この関数の作業領域が残って onCleanup が呼ばれず、「録画中」の窓と ffmpeg が
% 残った (2026-10-24 Windows。発表窓を閉じて止めたとき、ffmpeg が画面を写し続けていた)
events = {}; pid = NaN; ctl = []; P = [];
try
P = asl.Presenter(viewerDir, cfg, Fullscreen=false, OnEvent=@(name, data) addEvent(name, data));
P.Fig.Position = [60 40 opts.Size(1) opts.Size(2)];          % 下に寄せて、上に「録画中」の窓の場所を空ける
try, P.Fig.WindowStyle = "alwaysontop"; catch, end         % ほかの窓が重なると画面ごと録られてしまう (VS Code が手前に来て失敗した)
pause(2.5);
P.send("hud", struct(on=false));                     % 枚数や段階の表示 (HUD) は録らない
P.send("recording", struct(on=true));                % 録画の間はキー・クリック・ホイールを受け付けない (Esc は「録画を止める」)
figure(P.Fig); drawnow;                                             % ページが整うのを待つ (ready)
drawnow;
stopRequested = false;
nSlides = numel(tl.slides);
estSec = estimateSec(tl, optField(cfg, "narrationGap", 1.0));
ctl = [];
if opts.Control
    ctl = controlWindow(P.Fig.Position, nSlides, estSec, @() requestStop());
end

% --- ffmpeg を起動 ---
if ispc
    % gdigrab の "title=<窓の題>" は窓の描画を直接読むので、GPU で描く uihtml (Chromium) の窓は真っ黒になった
    % (Windows で発覚。1157 コマすべて輝度 16)。画面に表示された見た目を録るため、"desktop" から窓のクライアント領域
    % (物理画素の画面座標。表示の拡大率 150% なら 1280×720 の窓は 1920×1080) を切り出す。窓は alwaysontop で手前にある。
    % 窓を探す題は英数字の一意の名前にする (「AnimatedSlide プレゼン」は空白と日本語でコマンドラインが切れた)
    P.Fig.Name = "AnimatedSlideRecording" + string(randi(1e9)); figure(P.Fig); drawnow; pause(0.5);
    g = windowRectWin(P.Fig.Name);
    g(3:4) = g(3:4) - mod(g(3:4), 2);                                  % yuv420p は偶数
    args = [ff, "-y", "-loglevel", "warning", "-f", "gdigrab", "-framerate", string(opts.Fps), "-draw_mouse", "0", ...
            "-offset_x", string(g(1)), "-offset_y", string(g(2)), "-video_size", sprintf("%dx%d", g(3), g(4)), "-i", "desktop", ...
            "-c:v", "libx264", "-preset", "veryfast", "-tune", "zerolatency", "-crf", "20", "-pix_fmt", "yuv420p", "-flush_packets", "1", tmpVideo];
elseif isunix && ~ismac
    g = windowGeometry(P.Fig.Name);
    disp_ = string(getenv("DISPLAY")); if strlength(disp_) == 0, disp_ = ":0"; end
    args = [ff, "-y", "-loglevel", "warning", "-f", "x11grab", "-framerate", string(opts.Fps), "-draw_mouse", "0", ...
            "-video_size", sprintf("%dx%d", g(3), g(4)), "-i", sprintf("%s+%d,%d", disp_, g(1), g(2)), ...
            "-c:v", "libx264", "-preset", "veryfast", "-tune", "zerolatency", "-crf", "20", "-pix_fmt", "yuv420p", "-flush_packets", "1", tmpVideo];
end
pid = startBackground(args, logFile);
% 最初のコマが書かれるのを待ち、その時刻を映像の原点とする (zerolatency + flush_packets で最初のコマがすぐファイルに出る)
t0 = tic; vid0 = [];
while toc(t0) < 10
    d = dir(tmpVideo);
    if ~isempty(d) && d.bytes > 0, vid0 = datetime("now"); break; end
    pause(0.02);
end
if isempty(vid0), error("asl:ffmpegStart", "ffmpeg が録り始めませんでした: %s", string(fileread(logFile))); end
pause(opts.LeadSec);

% --- 始めて、最後まで読み終えるのを待つ ---
tStart = datetime("now");
P.start();
done = false; t1 = tic;
slide = 1;
% 手前に出し直さない (入力を奪い、打ったキーが発表窓のショートカットになった)。最前面 (alwaysontop) のままにしておく
while toc(t1) < opts.MaxSec
    pause(0.2);
    if ~P.isOpen() || stopRequested, break; end
    for i = 1:numel(events)
        e = events{i};
        if e.name == "narration" && isfield(e.data, "phase") && string(e.data.phase) == "done", done = true; end
        if e.name == "recordStop", stopRequested = true; end                % 発表窓で Esc
        if e.name == "state" && isfield(e.data, "slide"), slide = double(e.data.slide); end
    end
    if done || stopRequested, break; end
    if ~isempty(ctl), showProgress(ctl, slide, nSlides, toc(t1), estSec); end
end
if ~stopRequested, pause(opts.TailSec); end
if ~isempty(ctl), showProgress(ctl, slide, nSlides, toc(t1), estSec, asl.tr("仕上げています (映像と声を合わせています)…")); end
P.close();
stopBackground(pid);
pause(0.5);

% --- 音声トラック (イベントの時刻に WAV を置く) ---
fs = 48000;
total = seconds(datetime("now") - vid0) + 1;
mix = zeros(round(total * fs), 1);
for i = 1:numel(events)
    e = events{i};
    if e.t < tStart, continue; end                        % 始める前 (案内が出ている間) の音は入れない
    wav = "";
    if e.name == "narration" && isfield(e.data, "phase") && string(e.data.phase) == "start"
        k = e.data.slide; sl = tl.slides(k); if iscell(sl), sl = sl{1}; end
        if isfield(sl, "narration") && isfield(sl.narration, "audio"), wav = string(sl.narration.audio); end
    elseif e.name == "sayStart" && isfield(e.data, "audio") && ~isempty(e.data.audio)
        wav = string(e.data.audio);
    end
    if strlength(wav) == 0, continue; end
    f = fullfile(viewerDir, wav);
    if ~isfile(f), continue; end
    [y, fy] = audioread(f); y = mean(y, 2);
    if fy ~= fs, y = resample(y, fs, fy); end
    i0 = round(seconds(e.t - vid0) * fs) + 1;
    if i0 < 1, i0 = 1; end
    i1 = min(numel(mix), i0 + numel(y) - 1);
    if i1 > i0, mix(i0:i1) = mix(i0:i1) + y(1:i1 - i0 + 1); end
end
mix = mix / max(1, max(abs(mix)) / 0.9);
audiowrite(tmpAudio, mix, fs);

% --- 合わせて MP4 に (Windows も .ps1 で。空白・日本語・$ を含むパスのため) ---
muxArgs = [ff, "-y", "-loglevel", "error", "-i", tmpVideo, "-i", tmpAudio, "-c:v", "copy", "-c:a", "aac", "-b:a", "160k", "-shortest", outFile];
if ispc
    [st, msg] = runPs("& " + psQuote(ff) + " " + strjoin(arrayfun(@psQuote, muxArgs(2:end)), " ") + " 2>&1");
else
    [st, msg] = system(strjoin(arrayfun(@q, muxArgs), " "));
end
if st ~= 0, error("asl:ffmpegMux", "映像と音声を合わせられませんでした: %s", msg); end
catch err
    cleanupAll();
    rethrow(err);
end
cleanupAll();
out = outFile;
if stopRequested || ~done
    fprintf("録画を途中で止めました (%d 枚目まで): %s\n", slide, outFile);
else
    fprintf("録画しました: %s (%.0f 秒、%d×%d)\n", outFile, seconds(datetime("now") - vid0) - opts.TailSec, g(3), g(4));   % 実際に録った大きさ (Windows は表示の拡大率のぶん窓より大きい)
end

    function addEvent(name, data)
        events{end+1} = struct(t=datetime("now"), name=string(name), data=data);
    end
    function requestStop()
        stopRequested = true;
    end
    function cleanupAll()
        try, stopBackground(pid); catch, end                % 2 回呼んでも害はない
        if ~isempty(ctl), try, ctl.fig.CloseRequestFcn = ""; delete(ctl.fig); catch, end, end
        try, closeIfValid(P); catch, end
    end
end

function sec = estimateSec(tl, gap)
% 最後まで読むのにかかる時間の見込み (ナレーションの長さ + スライドの間)
s = tl.slides; if ~iscell(s), s = num2cell(s); end
sec = 0;
for k = 1:numel(s)
    if isfield(s{k}, "narration") && isfield(s{k}.narration, "dur"), sec = sec + double(s{k}.narration.dur); end
    sec = sec + gap;
end
end

function ctl = controlWindow(presPos, nSlides, estSec, onStop)
% 「録画中」の小さな窓。発表窓の外に最前面で出す (発表窓に重なると録画に写る): 右に入ればそこ、入らなければ発表窓の上に横長で。
% どちらにも入らない画面では、発表窓の右上の角に重ねるより、上の端に寄せて置く (表示の拡大率 150% の 1536×1024 では上に入る)
scr = get(groot, "ScreenSize");
titleBar = 40;                                      % 窓の題の帯のぶん (Position は中身の大きさ)
if presPos(1) + presPos(3) + 24 + 380 <= scr(3)
    w = 380; h = 240; x = presPos(1) + presPos(3) + 24; y = presPos(2) + presPos(4) - h;
else
    w = min(640, scr(3) - presPos(1) - 10); h = 150;
    x = presPos(1); y = presPos(2) + presPos(4) + titleBar;
    if y + h + titleBar > scr(4), h = max(110, scr(4) - y - titleBar); end
end
fig = uifigure(Name=asl.tr("録画中") + " - AnimatedSlide", Position=[x y w h], WindowStyle="alwaysontop", Resize="off", ...
    CloseRequestFcn=@(~, ~) onStop(), KeyPressFcn=@(~, e) onKey(e));
g = uigridlayout(fig, [3 1], RowHeight={"fit", "1x", 34}, Padding=10, RowSpacing=4);
top = uigridlayout(g, [1 2], ColumnWidth={"fit", "1x"}, Padding=0, ColumnSpacing=12);
uilabel(top, Text="● " + asl.tr("録画中"), FontSize=18, FontWeight="bold", FontColor=[0.85 0.1 0.1]);
prog = uilabel(top, Text=sprintf(asl.tr("%d / %d 枚・経過 %s・残り約 %s"), 1, nSlides, "0:00", mmss(estSec)), FontSize=14);
note = uilabel(g, WordWrap="on", FontSize=12, Text=asl.tr( ...
    "発表窓の上にほかの窓を重ねないでください (重ねた窓も写ります)。ほかの作業はできます (発表窓にはキーもクリックも効きません)。止めるときは下のボタンか、発表窓で Esc。"));
uibutton(g, Text="■ " + asl.tr("録画を止める"), FontSize=14, FontWeight="bold", ButtonPushedFcn=@(~, ~) onStop());
ctl = struct(fig=fig, prog=prog, note=note);
drawnow;
    function onKey(e)
        if e.Key == "escape", onStop(); end
    end
end

function showProgress(ctl, slide, nSlides, elapsed, estSec, msg)
if ~isvalid(ctl.fig), return; end
txt = sprintf(asl.tr("%d / %d 枚・経過 %s・残り約 %s"), min(slide, nSlides), nSlides, mmss(elapsed), mmss(max(0, estSec - elapsed)));
if nargin >= 6, txt = string(msg); end
if ctl.prog.Text ~= txt, ctl.prog.Text = txt; drawnow limitrate; end
end

function s = mmss(sec)
sec = round(sec); s = sprintf("%d:%02d", floor(sec / 60), mod(sec, 60));
end

function g = windowGeometry(name)
% Linux: xwininfo で窓 (クライアント領域) の位置と大きさ
[st, txt] = system(sprintf('xwininfo -name "%s"', name));
if st ~= 0, error("asl:xwininfo", "窓が見つかりません (xwininfo): %s", name); end
x = str2double(regexp(txt, 'Absolute upper-left X:\s+(-?\d+)', 'tokens', 'once'));
y = str2double(regexp(txt, 'Absolute upper-left Y:\s+(-?\d+)', 'tokens', 'once'));
w = str2double(regexp(txt, 'Width:\s+(\d+)', 'tokens', 'once'));
h = str2double(regexp(txt, 'Height:\s+(\d+)', 'tokens', 'once'));
w = w - mod(w, 2); h = h - mod(h, 2);                   % yuv420p は偶数
g = [max(0, x), max(0, y), w, h];
end

function s = q(a)
% コマンドラインの引数を囲む (Linux/macOS は ' で。$・` が展開されない。Windows は ")
a = char(string(a));
if ispc, s = string(['"' a '"']); else, s = string(['''' replace(a, '''', '''\''''') '''']); end
end

function deleteIfExists(files)
for f = files, if isfile(f), delete(f); end, end
end

function closeIfValid(P)
try, if isvalid(P), delete(P); end, catch, end
end

function pid = startBackground(args, logFile)
% ffmpeg を背景で起動して PID を返す (この MATLAB には Java が無いので system で)
cmd = strjoin(arrayfun(@q, args), " ");
if ispc
    % PowerShell の命令は .ps1 (BOM 付き UTF-8) に書いて -File で実行する。-Command "…" に 1 行で渡すと、外側の " と
    % 引数を囲む " がぶつかって空白を含む引数が切れ、日本語のパス (出力先・MATLAB Drive) もコードページで壊れる
    body = "$p = Start-Process -FilePath " + psQuote(args(1)) + " -ArgumentList " + psQuote(strjoin(arrayfun(@(a) """" + string(a) + """", args(2:end)), " ")) + ...
        " -PassThru -WindowStyle Hidden -RedirectStandardError " + psQuote(logFile) + newline + "$p.Id" + newline;
    [st, out] = runPs(body);
else
    [st, out] = system(cmd + " > " + q(logFile) + " 2>&1 & echo $!");
end
if st ~= 0, error("asl:ffmpegStart", "ffmpeg を起動できません: %s", out); end
pid = str2double(regexp(strtrim(out), '\d+$', 'match', 'once'));
end

function [st, out] = runPs(body)
% PowerShell の命令を .ps1 (BOM 付き UTF-8) に書いて -File で実行する (Windows)。-Command "…" に 1 行で渡すと、
% 外側の " と引数を囲む " がぶつかって空白を含む引数が切れ、日本語 (出力先・MATLAB Drive のパス) もコードページで壊れる。
% Windows PowerShell 5.1 は BOM の無い .ps1 を ANSI として読むので BOM を付ける
ps1 = string(tempname) + ".ps1";
fid = fopen(ps1, "w"); fwrite(fid, [uint8([239 187 191]), unicode2native(char(body), "UTF-8")]); fclose(fid);
c = onCleanup(@() delete(ps1));
[st, out] = system("powershell -NoProfile -ExecutionPolicy Bypass -File """ + ps1 + """");
end

function s = psQuote(s)
% PowerShell の単一引用符の文字列 (中の ' は '' にする)
s = "'" + replace(string(s), "'", "''") + "'";
end

function g = windowRectWin(title)
% 題が title の窓のクライアント領域を、物理画素の画面座標 [x y w h] で返す (Windows。DPI を意識するプロセスとして測る。
% 2 台目のモニタが主画面の上や左にあると x・y は負になる。gdigrab の desktop の offset もこの座標)
body = join([
    "Add-Type @"""
    "using System; using System.Runtime.InteropServices;"
    "public class AslWin {"
    "  [DllImport(""user32.dll"")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);"
    "  [DllImport(""user32.dll"", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);"
    "  [DllImport(""user32.dll"")] public static extern bool GetClientRect(IntPtr h, out RECT r);"
    "  [DllImport(""user32.dll"")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);"
    "  public struct RECT { public int L, T, R, B; }"
    "  public struct POINT { public int X, Y; }"
    "}"
    """@"
    "[void][AslWin]::SetProcessDpiAwarenessContext([IntPtr](-4))"
    "$h = [AslWin]::FindWindow([NullString]::Value, " + psQuote(title) + ")"
    "if ($h -eq [IntPtr]::Zero) { 'notfound'; exit 1 }"
    "$r = New-Object AslWin+RECT; [void][AslWin]::GetClientRect($h, [ref]$r)"
    "$p = New-Object AslWin+POINT; [void][AslWin]::ClientToScreen($h, [ref]$p)"
    "'' + $p.X + ' ' + $p.Y + ' ' + $r.R + ' ' + $r.B"], newline);
[st, out] = runPs(body);
v = str2double(regexp(strtrim(string(out)), '(-?\d+) (-?\d+) (\d+) (\d+)$', "tokens", "once"));
if st ~= 0 || numel(v) ~= 4 || any(isnan(v)) || any(v(3:4) < 16)
    error("asl:noWindow", "発表窓の位置を測れません (%s): %s", title, strtrim(string(out)));
end
g = v;
end

function stopBackground(pid)
% ffmpeg を止める。Linux は SIGINT (ファイルを閉じて終わる)、Windows は taskkill (中間ファイルは mkv なので壊れにくい)
if isnan(pid), return; end
if ispc
    % 止まったかを確かめる (taskkill が効かずに ffmpeg が残り、画面を写し続けていた。2026-10-24 Windows)
    for attempt = 1:3
        system(sprintf("taskkill /PID %d /T /F > nul 2>&1", pid));
        t = tic;
        while toc(t) < 3
            [~, o] = system(sprintf("tasklist /FI ""PID eq %d"" /NH", pid));
            if ~contains(o, string(pid)), return; end
            pause(0.2);
        end
        runPs(sprintf("Stop-Process -Id %d -Force -ErrorAction SilentlyContinue", pid));
    end
    warning("asl:ffmpegStop", "ffmpeg (PID %d) を止められませんでした。タスク マネージャーで終了してください。", pid);
else
    system(sprintf("kill -INT %d 2>/dev/null", pid));
    t = tic;
    while toc(t) < 10
        [st, ~] = system(sprintf("kill -0 %d 2>/dev/null", pid));
        if st ~= 0, break; end
        pause(0.1);
    end
end
end

function v = optField(cfg, name, default)
if isfield(cfg, name) && ~isempty(cfg.(name)), v = cfg.(name); else, v = default; end
end
