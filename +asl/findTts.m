function [cfg, tool] = findTts(cfg)
% FINDTTS  この PC で使える音声合成を設定に入れる (キャラクターの声の合成に使う)
%
%   [cfg, tool] = asl.findTts(cfg)
%
%   Windows は cfg.ttsEngine のまま (windows / winrt / sbv2 …)。
%   それ以外で cfg.ttsEngine が windows / winrt (Windows でしか使えない) か、command で cfg.ttsCommand が
%   空のときは、slc.findTtsCommand (say / Open JTalk / espeak-ng) → pyopenjtalk の venv
%   (~/.local/share/asl/python-tts。tools/openjtalk_tts.py) の順に探して command エンジンにする。
%   tool は見つけた道具の名前 ("" なら見つからない = 吹き出しだけになる)。

tool = string(cfg.ttsEngine);
needCommand = ~ispc && ismember(cfg.ttsEngine, ["windows", "winrt"]);
needCommand = needCommand || (cfg.ttsEngine == "command" && ~(contains(cfg.ttsCommand, "{in}") && contains(cfg.ttsCommand, "{out}")));
if ~needCommand, return; end

[cmd, t] = slc.findTtsCommand(cfg.audioLang);
if cmd == ""
    [py, script, voiceFile] = slc.findPyOpenJTalk(cfg);            % SlideCore の tools/openjtalk_tts.py (0.18.0。声は cfg.ojtVoice)
    if py ~= "" && pyOk(py)
        cmd = sprintf('"%s" "%s" --in "{in}" --out "{out}"', py, script);
        if strlength(voiceFile) > 0, cmd = cmd + sprintf(' --voice "%s"', voiceFile); end
        t = "pyopenjtalk";
    end
end
if cmd == ""
    tool = "";
    return
end
cfg.ttsEngine = "command";
cfg.ttsCommand = cmd;
tool = t;
end

function tf = pyOk(py)
% pyopenjtalk と soundfile が読めるか
[st, ~] = system(sprintf('"%s" -c "import pyopenjtalk, soundfile"', py));
tf = st == 0;
end

function py = pythonTts()
% pyopenjtalk の入った Python (asl の venv)
py = "";
if ispc
    cands = fullfile(string(getenv("LOCALAPPDATA")), "asl", "python-tts", "Scripts", "python.exe");
else
    cands = fullfile(string(getenv("HOME")), ".local", "share", "asl", "python-tts", "bin", "python");
end
for c = cands
    if ~isfile(c), continue; end
    [st, ~] = system(sprintf('"%s" -c "import pyopenjtalk, soundfile"', c));
    if st == 0, py = c; return; end
end
end
