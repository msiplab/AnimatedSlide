function [cmd, exe, model] = whisperCommand(cfg, wav, outBase, lang)
% WHISPERCOMMAND  whisper.cpp (whisper-cli) で 16 kHz の WAV を文字起こしするコマンドを作る
%
%   [cmd, exe, model] = asl.whisperCommand(cfg, "chunk.wav", "chunk", "ja")
%
%   slc.findWhisper の whisper-cli・モデル・VAD を使い、slc.transcribe と同じ指定
%   (-mc 0 -sns -np -ojf、VAD があれば --vad -vm … -vsd 400、スレッドはコア数) にする。
%   出力は outBase + ".json" (語ごとの時刻付き。slc.readTranscript で読む)。標準出力は捨てる
%   (文字起こしの中身をログに出さない)。exe が "" なら whisper.cpp がない。
%   短い切れ端 (相棒) 向けに cfg.companionAsrModel で小さいモデル (ggml-base など) を指定できる。

arguments
    cfg struct
    wav string
    outBase string
    lang string = "ja"
end
[exe, model, vad] = slc.findWhisper(cfg);
cmd = "";
if isfield(cfg, "companionAsrModel") && strlength(cfg.companionAsrModel) > 0 && isfile(cfg.companionAsrModel)
    model = string(cfg.companionAsrModel);
elseif exe ~= "" && (model == "" || contains(model, "large"))
    % 生の発表では速さを優先: 同じ models に base / small があればそれ
    d = fileparts(model); if d == "", d = fullfile(fileparts(fileparts(fileparts(exe))), "models"); end
    for nm = ["ggml-small.bin", "ggml-base.bin"]
        if isfile(fullfile(d, nm)), model = fullfile(d, nm); break; end
    end
end
if exe == "" || model == "", return; end
nt = feature("numcores");
quiet = " > /dev/null 2>&1"; if ispc, quiet = " > NUL 2>&1"; end
v = "";
if vad ~= "", v = sprintf(' --vad -vm "%s" -vsd 400', vad); end
cmd = sprintf('"%s" -m "%s" -l %s -t %d -mc 0 -sns -np -ojf%s -of "%s" -f "%s"%s', exe, model, lang, nt, v, outBase, wav, quiet);
end
