function [steps, msgs] = preSynthesize(steps, cfg, viewerDir, prog)
% PRESYNTHESIZE  発表前に、キャラクターのセリフ (@say と @cue の say=) をすべて音声にする
%
%   [steps, msgs] = asl.preSynthesize(steps, cfg, viewerDir)
%
%   steps(k).enter{i} (kind="say") と steps(k).cues{i}.args.say に、audio (viewer からの相対パス)、
%   env (口パクの包絡線)、dur (秒) を足す。音声は <outDir>/char_audio/cache に asl.lineAudio で作り
%   (条件が同じなら作り直さない)、<viewerDir>/media/char/ にコピーする。
%   cfg.sayMode が "bubble" のときや、この PC に音声合成がないときは合成しない (吹き出しだけ)。

arguments
    steps struct
    cfg struct
    viewerDir string
    prog = []
end
if isempty(prog), prog = @(varargin) []; end
msgs = strings(0, 1);
if isfield(cfg, "sayMode") && cfg.sayMode == "bubble", return; end
[v, tool] = asl.charVoiceConfig(cfg);
if tool == ""
    msgs(end+1) = "音声合成が使えないので、キャラクターのセリフは吹き出しだけにします (Windows の標準音声、Open JTalk、pyopenjtalk のどれかを入れると声が出ます)。";
    return
end
if tool == "pyopenjtalk"        % 表示義務のある声 (CREDITS.md)。使ったときに 1 回だけ知らせる
    msgs(end+1) = "音声合成に " + slc.ojtCredit(v) + " を使いました。" + ...
        "この音声を含む録音・動画を公開するときは表示が必要です (CREDITS.md)。";
end
cacheDir = fullfile(cfg.outDir, "char_audio", "cache");
mediaDir = fullfile(viewerDir, "media", "char");
if ~isfolder(mediaDir), mkdir(mediaDir); end
D = slc.readDict(cfg.dictFile);
if ismember("lang", D.Properties.VariableNames), D = D(D.lang == cfg.audioLang, :); end
n = numel(steps);
total = 0; failed = 0;
% 足りないキャッシュを先に並べて作る (下の 1 行ずつの処理はキャッシュを読むだけになる。並べてよいエンジンだけ:
% slc.ttsJobs)。拾う行と id は下の処理と同じ
if slc.ttsJobs(v) > 1
    jobs = {};
    for k = 1:n
        for i = 1:numel(steps(k).enter)
            e = steps(k).enter{i};
            if e.kind ~= "say" || ~isfield(e.args, "text") || (isfield(e.args, "mode") && e.args.mode == "bubble"), continue; end
            jobs{end + 1} = {sprintf("s%02d_e%02d", k, i), e.args.text, v, cacheDir, D}; %#ok<AGROW>
        end
        for i = 1:numel(steps(k).cues)
            c = steps(k).cues{i};
            if ~isfield(c.args, "say") || strlength(c.args.say) == 0 || (isfield(c.args, "mode") && c.args.mode == "bubble"), continue; end
            jobs{end + 1} = {sprintf("s%02d_c%02d", k, i), c.args.say, v, cacheDir, D}; %#ok<AGROW>
        end
    end
    slc.runParallel(@asl.lineAudio, jobs, MaxJobs=slc.ttsJobs(v), ...
        Progress=@(d, m) prog(d, m, "キャラクターのセリフを並べて音声にしています…"));
end
for k = 1:n
    prog(k, n, "キャラクターのセリフを音声にしています…");
    for i = 1:numel(steps(k).enter)
        e = steps(k).enter{i};
        if e.kind ~= "say" || ~isfield(e.args, "text"), continue; end
        if isfield(e.args, "mode") && e.args.mode == "bubble", continue; end
        [e, ok] = synth(e, e.args.text, sprintf("s%02d_e%02d", k, i));
        steps(k).enter{i} = e; total = total + 1; failed = failed + ~ok;
    end
    for i = 1:numel(steps(k).cues)
        c = steps(k).cues{i};
        if ~isfield(c.args, "say") || strlength(c.args.say) == 0, continue; end
        if isfield(c.args, "mode") && c.args.mode == "bubble", continue; end
        [c, ok] = synth(c, c.args.say, sprintf("s%02d_c%02d", k, i));
        steps(k).cues{i} = c; total = total + 1; failed = failed + ~ok;
    end
end
if failed > 0
    msgs(end+1) = sprintf("キャラクターのセリフ %d 件のうち %d 件を音声にできませんでした (吹き出しだけになります)。", total, failed);
end

    function [e, ok] = synth(e, text, id)
        ok = false;
        try
            [y, ~, wav] = asl.lineAudio(id, text, v, cacheDir, D);
            if isempty(y), return; end
            dst = fullfile(mediaDir, id + ".wav");
            a = dir(wav); b = dir(dst);
            if isempty(b) || a.bytes ~= b.bytes || abs(a.datenum - b.datenum) > 2 / 86400, copyfile(wav, dst); end
            e.audio = "media/char/" + id + ".wav";
            e.env = asl.envelope(y, v.sampleRate);
            e.dur = numel(y) / v.sampleRate;
            ok = true;
        catch err
            msgs(end+1) = sprintf("セリフ「%s」の合成: %s", extractBefore(text + "          ", 11), err.message);
        end
    end
end
