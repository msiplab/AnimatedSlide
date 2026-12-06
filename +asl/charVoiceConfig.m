function [v, tool] = charVoiceConfig(cfg)
% CHARVOICECONFIG  サブ (アシスタント) の声の合成に使う設定を作る
%
%   [v, tool] = asl.charVoiceConfig(cfg)
%
%   cfg.charVoiceEngine ("" なら cfg.ttsEngine = メインの声)、cfg.charVoice ("" なら cfg.voice)、cfg.charRate を入れ、
%   asl.findTts でこの PC で使えるエンジンに直す。tool が "" なら合成できない (吹き出しだけ)。
%   声の名前は、エンジンが pyopenjtalk なら ojtVoice (mei / m001)、Kokoro なら kokoroVoice にも入れる
%   (メインとサブで声を変えられるように。0.24.0)。

v = cfg;
if isfield(cfg, "charVoiceEngine") && strlength(cfg.charVoiceEngine) > 0, v.ttsEngine = cfg.charVoiceEngine; end
if isfield(cfg, "charVoice") && strlength(cfg.charVoice) > 0, v.voice = cfg.charVoice; end
if isfield(cfg, "charRate") && cfg.charRate > 0, v.rate = cfg.charRate; end
if isfield(cfg, "charVoice") && strlength(cfg.charVoice) > 0
    if v.ttsEngine == "pyopenjtalk", v.ojtVoice = lower(string(cfg.charVoice)); end
    if v.ttsEngine == "kokoro", v.kokoroVoice = string(cfg.charVoice); end
end
[v, tool] = asl.findTts(v);
end
