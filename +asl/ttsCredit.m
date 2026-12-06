function s = ttsCredit(v, tool, lang)
% TTSCREDIT  キャラクターの声に使った音声合成 (エンジンと声・モデル) を、画面に出す 1 行にする
%
%   [v, tool] = asl.charVoiceConfig(cfg);
%   s = asl.ttsCredit(v, tool)       % 例: "音声合成: Microsoft Haruka Desktop (Windows の音声合成)"
%   s = asl.ttsCredit(v, tool, "en") % 例: "Speech synthesis: Microsoft Zira Desktop (Windows speech)" (発表画面が英語のとき)
%
%   exportViewer が声を 1 つでも作ったときに timeline の config.ttsCredit に入れ、ページが発表画面の隅と
%   始める前の案内に出す (合成した声であることと、その声・モデルを明示する)。
%   表示義務のある声 (pyopenjtalk の HTS Voice「Mei」、CC BY 3.0) はその表示も含める (CREDITS.md)。

arguments
    v struct
    tool string
    lang string = "ja"
end
if lang == "en", s = creditEn(v, tool); return; end
s = "";
if strlength(tool) == 0, return; end
voice = "";
if isfield(v, "voice"), voice = string(v.voice); end
switch tool
    case "windows"
        s = "音声合成: " + voice + " (Windows の音声合成)";
    case "winrt"
        s = "音声合成: " + voice + " (Windows の音声合成 WinRT)";
    case "pyopenjtalk"
        s = "音声合成: " + slc.ojtCredit(v);           % 声 (Mei / M001) ごとの表示 (CC BY 3.0)
    case "open_jtalk"
        m = regexp(string(v.ttsCommand), '-m\s+"?([^"\s]+)', "tokens", "once");
        s = "音声合成: Open JTalk";
        if ~isempty(m), [~, nm] = fileparts(m(1)); s = s + " / 声: " + nm; end
    case "say"
        s = "音声合成: macOS say" + optional(voice);
    case "espeak-ng"
        s = "音声合成: eSpeak NG";
    case "sbv2"
        m = ""; if isfield(v, "sbv2Model"), [~, m] = fileparts(string(v.sbv2Model)); end
        s = "音声合成: Style-Bert-VITS2" + optional(m);
    case "sovits"
        s = "音声合成: GPT-SoVITS";
    case "kokoro"
        s = "音声合成: Kokoro-82M (" + asl.getf(v, "kokoroVoice", "af_heart") + ")";
    case "command"
        [~, nm] = fileparts(extractBefore(strtrim(string(v.ttsCommand)) + " ", " "));
        s = "音声合成: " + erase(nm, '"');
    otherwise
        s = "音声合成: " + tool + optional(voice);
end
end

function s = creditEn(v, tool)
s = "";
if strlength(tool) == 0, return; end
voice = ""; if isfield(v, "voice"), voice = string(v.voice); end
switch tool
    case "windows", s = "Speech synthesis: " + voice + " (Windows speech)";
    case "winrt", s = "Speech synthesis: " + voice + " (Windows speech, WinRT)";
    case "pyopenjtalk", s = "Speech synthesis: " + slc.ojtCredit(v, "en");
    case "open_jtalk", s = "Speech synthesis: Open JTalk";
    case "say", s = "Speech synthesis: macOS say" + optional(voice);
    case "espeak-ng", s = "Speech synthesis: eSpeak NG";
    case "sbv2"
        m = ""; if isfield(v, "sbv2Model"), [~, m] = fileparts(string(v.sbv2Model)); end
        s = "Speech synthesis: Style-Bert-VITS2" + optional(m);
    case "sovits", s = "Speech synthesis: GPT-SoVITS";
    case "kokoro", s = "Speech synthesis: Kokoro-82M (" + asl.getf(v, "kokoroVoice", "af_heart") + ")";
    otherwise, s = "Speech synthesis: " + tool + optional(voice);
end
end

function t = optional(x)
t = "";
if strlength(x) > 0, t = " (" + x + ")"; end
end
