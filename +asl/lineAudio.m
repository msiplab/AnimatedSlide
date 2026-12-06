function [y, words, wav] = lineAudio(id, text, cfg, cacheDir, D)
% LINEAUDIO  キャラクターのセリフ 1 行の音声を返す (合成条件が同じならキャッシュを使う)
%
%   [y, words, wav] = asl.lineAudio("s02_e01", "こんにちは", cfg, cacheDir)
%   [y, words, wav] = asl.lineAudio(id, text, cfg, cacheDir, D)     % D: 読み替え辞書 (slc.readDict)
%
%   slc.speechAudio と同じ考え方で、ファイル名を id にしたもの。cacheDir/<id>.wav と .json (合成条件と語の時刻)。
%   cfg は キャラクターの声の設定 (asl.charVoiceConfig で作る)。text が空なら y は空。
%   words は [文字位置, 秒] (エンジンが返さないときは空)。

arguments
    id string
    text string
    cfg struct
    cacheDir string
    D = []
end
words = zeros(0, 2);
if strlength(strtrim(text)) == 0, y = zeros(0, 1); wav = ""; return; end
if ~isfolder(cacheDir), mkdir(cacheDir); end
id = regexprep(id, '[^A-Za-z0-9_\-]', '_');
wav = fullfile(cacheDir, id + ".wav");
meta = fullfile(cacheDir, id + ".json");

if isempty(D), D = slc.readDict(""); end
noMarks = repmat(struct(pos=0, kind="", word="", x=NaN, y=NaN), 0, 1);
ttsText = slc.ttsText(text, noMarks, D);
rate = cfg.rate;

key = struct(text=ttsText, engine=cfg.ttsEngine, voice=cfg.voice, cloudOptions=cfg.cloudOptions, rate=rate, sampleRate=cfg.sampleRate);
if cfg.ttsEngine == "command", key.command = cfg.ttsCommand; end
if cfg.ttsEngine == "kokoro", key.kokoro = asl.getf(cfg, "kokoroVoice", "af_heart"); end
if cfg.ttsEngine == "pyopenjtalk", key.ojt = asl.getf(cfg, "ojtVoice", "mei"); key.ojtSplit = 2; end   % Open JTalk の声を変えたら・長い区切りの分け方を変えたら (SlideCore 0.13.0・0.13.1) 作り直す
if cfg.ttsEngine == "sbv2"
    r = dir(cfg.sbv2Model); t = 0; if ~isempty(r), t = r.datenum; end
    key.sbv2 = struct(model=cfg.sbv2Model, modelTime=t, intonation=cfg.sbv2Intonation, length=cfg.sbv2Length, ...
        style=asl.getf(cfg, "sbv2Style", ""), styleWeight=asl.getf(cfg, "sbv2StyleWeight", 1));
end
if cfg.ttsEngine == "sovits"
    r = dir(cfg.sovitsRef); t = 0; if ~isempty(r), t = r.datenum; end
    key.sovits = struct(ref=cfg.sovitsRef, refTime=t, version=cfg.sovitsVersion, flatten=cfg.sovitsFlatten, ...
        model=asl.getf(cfg, "sovitsModel", ""), gpt=asl.getf(cfg, "sovitsGpt", ""));
end
if isfile(wav) && isfile(meta)
    m = jsondecode(asl.readText(meta));
    if isfield(m, "key") && isequal(jsonencode(m.key), jsonencode(key))
        y = audioread(wav);
        words = reshape(m.words, [], 2);
        return
    end
end

[y, words] = slc.synthesize(ttsText, cfg, rate);
audiowrite(wav, y, cfg.sampleRate, BitsPerSample=16);
fid = fopen(meta, "w", "n", "UTF-8");
fprintf(fid, "%s", jsonencode(struct(key=key, words=words)));
fclose(fid);
y = audioread(wav);        % 16 bit に量子化した値にそろえる (キャッシュと同じ値にする)
end
