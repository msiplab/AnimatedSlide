function [narr, msgs] = narrationAudio(S, cfg, viewerDir, prog)
% NARRATIONAUDIO  キャラクターが読むナレーション (スライドごとのセリフ全体) を用意し、[*語] の時刻を求める
%
%   [narr, msgs] = asl.narrationAudio(S, cfg, viewerDir)
%
%   メインの声 (cfg.mainVoice) が "synth" (音声合成) / "takes" (吹き込み) のとき、exportViewer が呼ぶ。セリフは cfg.audioLang の列 (text / textEn)。
%   声は narrator: "character" = (音声合成。asl.preSynthesize と同じ asl.charVoiceConfig、キャッシュは <outDir>/char_audio/cache)
%   / "takes" (VoicedSlide で吹き込んだ自分の声 <takesDir>/slideNN.wav = slc.takeAudio。吹き込みの無いスライドは音声合成)。
%   narr{k} = struct(audio, env, dur, marks, text, sub, synth) か [] (セリフが空・合成できない)。
%     audio : viewer からの相対パス (media/char/nNN.wav)
%     env   : 口パクの包絡線 (asl.envelope、50 Hz)
%     dur   : 秒
%     marks : [*語] ごとの読み上げ時刻 (秒。段階 i = marks(i))。VoicedSlide と同じ slc.markTime
%             (音声合成が語の時刻を返さなければ文字数の比率で推定)。吹き込みでは、録音中のクリックが [*語] と同じ数ならその時刻、
%             無ければ文字起こし (slc.takeWords。cfg.takeWords、PC の中の whisper.cpp) の語の時刻、それも無ければ文字数の比
%     text  : 読んだ文 (印を除いたもの)。sub.ja / sub.en は字幕用
%     synth : 合成した声か (false = 吹き込み)。still : 前のページ用 (吹き込みなら口を止める)。0.23.0 からはメインの口が動く (config.cast)
%     subs  : 字幕を cfg.subMaxChars / subMaxCharsEn 文字までに分けたもの (slc.splitSubtitle)。subs.ja / en = {struct(s, t)}、
%             t は出し始める秒 (読んだ言語は語の時刻、もう一方は文字数の比)。上限が両方 0 なら無い (ページは sub を 1 つで出す)
%     synth : 音声合成で作ったか (false = 吹き込み。exportViewer は synth が 1 つも無ければ音声合成の表示を出さない)

arguments
    S table
    cfg struct
    viewerDir string
    prog = []
end
if isempty(prog), prog = @(varargin) []; end
n = height(S);
narr = cell(n, 1);
msgs = strings(0, 1);
useTakes = string(asl.getf(cfg, "mainVoice", "synth")) == "takes";
takesDir = "";
if useTakes
    takesDir = string(asl.getf(cfg, "takesDir", ""));
    if strlength(takesDir) == 0, takesDir = fullfile(cfg.outDir, "takes"); end
    if ~isfolder(takesDir)
        msgs(end+1) = sprintf("吹き込みのフォルダがありません: %s (VoicedSlide の［● 録音］で録るか、設定の［吹き込みのフォルダ］で選んでください)", takesDir);
    end
end
% 合成の声はいつもメインの声 (設定の「声 (音声合成)」= VoicedSlide と共通。吹き込みの無いスライドの代読も同じ)。
% サブの声 (charVoiceEngine …) は @say・質問・返事にだけ使う (代読と相棒の声を分ける。0.22.0 → 役で整理 0.24.0)
[v, tool] = asl.findTts(cfg);
canSynth = tool ~= "";
if ~canSynth && ~useTakes
    msgs(end+1) = "音声合成が使えないので、メインの声の読み上げは作れません (自分で話す形になります)。";
    return
end
fs = cfg.sampleRate;
if canSynth, fs = v.sampleRate; end
cacheDir = fullfile(cfg.outDir, "char_audio", "cache");
mediaDir = fullfile(viewerDir, "media", "char");
if ~isfolder(mediaDir), mkdir(mediaDir); end
D = slc.readDict(cfg.dictFile);
if ismember("lang", D.Properties.VariableNames), D = D(D.lang == cfg.audioLang, :); end
textVar = slc.langVar(cfg.audioLang);
failed = 0; nTakes = 0; nSynthFallback = 0;
maxJa = cfgNum(cfg, "subMaxChars", 40); maxEn = cfgNum(cfg, "subMaxCharsEn", 80);
% 合成だけで読むときは、足りないキャッシュを先に並べて作る (下の 1 枚ずつの処理はキャッシュを読むだけになる。
% 並べてよいエンジンだけ: slc.ttsJobs)
if canSynth && ~useTakes && slc.ttsJobs(v) > 1
    jobs = {};
    for k = 1:n
        [p, mk] = slc.parseMarkers(string(S.(textVar)(k)));
        if strlength(strtrim(p)) == 0, continue; end
        if isempty(mk), tts = p; else, tts = slc.ttsText(p, mk, D); end
        jobs{end + 1} = {sprintf("n%02d", k), tts, v, cacheDir, D}; %#ok<AGROW>
    end
    slc.runParallel(@asl.lineAudio, jobs, MaxJobs=slc.ttsJobs(v), ...
        Progress=@(d, m) prog(d, m, "ナレーションを並べて音声にしています…"));
end
for k = 1:n
    raw = string(S.(textVar)(k));
    [plain, marks] = slc.parseMarkers(raw);
    [plainJa, ~] = slc.parseMarkers(string(S.text(k)));
    [plainEn, ~] = slc.parseMarkers(string(S.textEn(k)));
    took = false; y = zeros(0, 1); clicks = zeros(0, 3);
    try
        id = sprintf("n%02d", k);
        dst = fullfile(mediaDir, id + ".wav");
        if useTakes
            [y, clicks, took] = slc.takeAudio(takesDir, k, fs);
        end
        if took
            prog(k, n, "吹き込みの声を整えています…");
            nTakes = nTakes + 1;
            if isempty(y), continue; end
            audiowrite(dst, y, fs, BitsPerSample=16);
            tts = plain; ttsPos = [marks.pos];
            words = zeros(0, 2);
            if numel(marks) > 0 && asl.getf(cfg, "takeWords", true)
                words = slc.takeWords(takesDir, k, plain, cfg, fs);
            end
        else
            if strlength(strtrim(raw)) == 0, continue; end
            if ~canSynth, continue; end            % 吹き込みが無く、合成もできない: 発表者が話す
            prog(k, n, "キャラクターのナレーションを音声にしています…");
            if useTakes, nSynthFallback = nSynthFallback + 1; end
            if isempty(marks)
                tts = plain; ttsPos = zeros(0, 1);
            else
                [tts, ttsPos] = slc.ttsText(plain, marks, D);
            end
            [y, words, wav] = asl.lineAudio(id, tts, v, cacheDir, D);
            if isempty(y), continue; end
            a = dir(wav); b = dir(dst);
            if isempty(b) || a.bytes ~= b.bytes || abs(a.datenum - b.datenum) > 2 / 86400, copyfile(wav, dst); end
        end
        dur = numel(y) / fs;
        t = zeros(1, numel(marks));
        if took && ~isempty(clicks) && size(clicks, 1) == numel(marks)
            t = min(max(clicks(:, 1)', 0), dur);             % 録音中のクリック (VoicedSlide) が [*語] と同じ数: その時刻で段階を進める
        else
            if took && ~isempty(clicks) && numel(marks) > 0
                msgs(end+1) = sprintf("スライド %d: 録音中のクリックが %d 回で [*語] の %d 個と違うので、クリックの時刻は使いません", k, size(clicks, 1), numel(marks)); %#ok<AGROW>
            end
            for i = 1:numel(marks), t(i) = slc.markTime(ttsPos(i), words, strlength(tts), dur); end
        end
        narr{k} = struct(audio="media/char/" + id + ".wav", env=asl.envelope(y, fs), dur=dur, ...
            marks=t, text=plain, sub=struct(ja=plainJa, en=plainEn), synth=~took, still=took);   % still は config.cast の無い前のページ用 (0.23.0 からは役で決まる。asl.castConfig)
        if maxJa > 0 || maxEn > 0                    % 長い字幕を分けて、読み上げの時刻に出す (0 なら全体を 1 つ)
            narr{k}.subs = struct(ja={subParts(plainJa, "ja", maxJa)}, en={subParts(plainEn, "en", maxEn)});
        end
    catch err
        failed = failed + 1;
        msgs(end+1) = sprintf("スライド %d のナレーション: %s", k, err.message); %#ok<AGROW>
    end
end
if failed > 0
    msgs(end+1) = sprintf("ナレーション %d 枚を音声にできませんでした (そのスライドは発表者が話す形になります)。", failed);
end
if useTakes && nSynthFallback > 0 && canSynth
    [vc, toolC] = asl.charVoiceConfig(cfg);
    if toolC ~= "" && string(vc.ttsEngine) == string(v.ttsEngine) && string(vc.voice) == string(v.voice)
        msgs(end+1) = "代読の声 (発表者の声) とキャラクターの声が同じです。キャラクターは相棒なので、設定の［キャラクターの声のエンジン］か［キャラクターの声の名前］で別の声にすると自然です。";
    end
end
if useTakes
    msgs(end+1) = sprintf("吹き込みの声: %d 枚 (%s)。吹き込みの無いスライド %d 枚は%s", nTakes, takesDir, nSynthFallback, ...
        ternary(canSynth, "音声合成で読みます", "音声合成が使えないので発表者が話す形になります"));
end

    function L = subParts(txt, lang, maxChars)
        % 字幕 1 枚ずつ {s, t}。t は出し始める秒: 読み上げた言語なら字幕の始まりの語の時刻 ([*語] と同じ slc.markTime)、
        % もう一方の言語は文字数の比。吹き込みでは語の時刻 (文字起こし) がセリフの文字位置なので、そのまま使う
        L = {};
        if maxChars <= 0, maxChars = Inf; end
        [parts, pos] = slc.splitSubtitle(txt, maxChars, lang);
        if isempty(parts), return; end
        if lang == cfg.audioLang && txt == plain
            if took
                tt = arrayfun(@(q) slc.markTime(q, words, strlength(plain), dur), pos);
            else
                cut = struct(pos=num2cell([[marks.pos]'; pos]));
                [tts2, p2] = slc.ttsText(plain, cut, D);
                p2 = p2(end - numel(pos) + 1:end);
                tt = arrayfun(@(q) slc.markTime(q, words, strlength(tts2), dur), p2);
            end
        else
            tt = (pos - 1) / max(1, strlength(txt)) * dur;
        end
        tt(1) = 0;                                   % 最初の字幕は読み始めから
        tt = round(cummax(tt(:)), 2);
        L = arrayfun(@(i) struct(s=parts(i), t=tt(i)), 1:numel(parts), UniformOutput=false);
    end
end

function v = cfgNum(cfg, name, def)
if isfield(cfg, name) && ~isempty(cfg.(name)), v = double(cfg.(name)); else, v = def; end
end

function s = ternary(c, a, b)
if c, s = a; else, s = b; end
end
