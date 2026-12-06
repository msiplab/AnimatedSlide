function [text, T, sec] = transcribeWav(y, fs, cfg, workDir, lang)
% TRANSCRIBEWAV  音声 (配列) を PC の中で文字起こしする (whisper.cpp)
%
%   [text, T, sec] = asl.transcribeWav(y, fs, cfg, workDir)
%   [text, T, sec] = asl.transcribeWav(y, fs, cfg, workDir, "ja")
%
%   16 kHz モノラルの WAV を workDir に書いて whisper-cli に渡し、終わったら消す。
%   text : 文字起こし (1 つの string)。T : slc.readTranscript の結果 (cues / words)。sec : かかった秒。
%   whisper.cpp がなければ asl:noAsr のエラー。音声もテキストも PC の外に出さない。
%   同期して待つ (相棒は asl.AsyncFuture でこれを背景スレッドから呼ぶ)。

arguments
    y double
    fs double
    cfg struct
    workDir string
    lang string = "ja"
end
if ~isfolder(workDir), mkdir(workDir); end
y = mean(double(y), 2);
if fs ~= 16000
    [p, q] = rat(16000 / fs);
    y = resample(y, p, q);
end
stem = "asr_" + string(datetime("now", Format="HHmmss_SSS")) + "_" + sprintf("%04d", randi(9999));
wav = fullfile(workDir, stem + ".wav");
base = fullfile(workDir, stem);
audiowrite(wav, y, 16000, BitsPerSample=16);
c = onCleanup(@() cleanup([wav, base + ".json"]));
cmd = asl.whisperCommand(cfg, wav, base, lang);
if cmd == "", error("asl:noAsr", "whisper.cpp (whisper-cli とモデル) が見つかりません。"); end
t0 = tic;
[st, ~] = system(cmd);
sec = toc(t0);
if st ~= 0 || ~isfile(base + ".json")
    error("asl:asr", "文字起こしに失敗しました (whisper-cli の終了コード %d)。", st);
end
T = slc.readTranscript(base + ".json");
text = strjoin(strtrim(T.cues.text), "");
end

function cleanup(files)
for f = files
    if isfile(f), delete(f); end
end
end
