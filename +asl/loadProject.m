function cfg = loadProject(file)
% LOADPROJECT  project.json から設定を読み込む (足りない項目は asl.defaultConfig の既定値)
%
%   cfg = asl.loadProject("lecture_project.json")
%
%   読み方は SlideCore の slc.loadProject (…File / …Dir の相対パスは project.json のあるフォルダから解決する。
%   リポジトリに入れたチュートリアルの設定を、どの PC でもそのまま使えるように。asl.saveProject = slc.saveProject はその逆)。
%   知らない項目 (VoicedSlide だけの項目など) は捨てる。
%
%   前の版の役の書き方は、0.24.0 の mainChar / mainVoice / buddyChar / buddyVoice / buddyAsks に読み替える:
%     narrator  presenter → mainVoice live / takes → takes / character (代理モード) → synth / student (相棒モード) → live + buddyAsks
%     castMain  auto (代理モードはキャラクター、ほかは出さない) / none / portrait (cfg.portrait) / character (cfg.character) → mainChar
%     castBuddy auto (代理モード以外は出す) / on / off → buddyChar (cfg.character か "")
%     narrationVoice = takes (0.20〜0.21) → takes、takesMouth = move (0.22) → メイン = キャラクター・サブなし
%   1 人だけの代理モード (キャラクターが読む) は、位置も charPos のまま (mainPos)。

cfg = slc.loadProject(file, asl.defaultConfig());
% 姿に資料と一緒に置いたフォルダ (character.json のある所) を書いたときは、project.json からの相対を直す (0.26.0)
base = fileparts(slc.toAbs(file));
for nm = ["mainChar", "buddyChar"]
    v = string(cfg.(nm));
    if strlength(v) > 0 && (contains(v, "/") || contains(v, "\")) && ~isfile(fullfile(v, "character.json")) && isfile(fullfile(base, v, "character.json"))
        cfg.(nm) = string(fullfile(base, v));
    end
end
try
    raw = jsondecode(asl.readText(file));
catch
    return
end
if isfield(raw, "mainVoice") || isfield(raw, "mainChar") || isfield(raw, "buddyChar"), return; end   % 0.24.0 の書き方
narr = "presenter"; if isfield(raw, "narrator"), narr = string(raw.narrator); end
if isfield(raw, "narrationVoice") && string(raw.narrationVoice) == "takes" && narr == "character", narr = "takes"; end
ch = ""; if isfield(raw, "character"), ch = string(raw.character); end
if ismember(ch, ["(なし)", "(none)"]), ch = ""; end
castMain = "auto"; if isfield(raw, "castMain"), castMain = string(raw.castMain); end
castBuddy = "auto"; if isfield(raw, "castBuddy"), castBuddy = string(raw.castBuddy); end
if isfield(raw, "takesMouth") && string(raw.takesMouth) == "move" && ~isfield(raw, "castMain")
    castMain = "character"; castBuddy = "off";
end
switch narr
    case "takes", cfg.mainVoice = "takes";
    case "character", cfg.mainVoice = "synth";
    case "student", cfg.mainVoice = "live"; cfg.buddyAsks = true;
    otherwise, cfg.mainVoice = "live";
end
if castMain == "auto", if narr == "character", castMain = "character"; else, castMain = "none"; end, end
switch castMain
    case "portrait", if isfield(raw, "portrait"), cfg.mainChar = string(raw.portrait); else, cfg.mainChar = ""; end
    case "character", cfg.mainChar = ch;
    otherwise, cfg.mainChar = "";
end
if castBuddy == "auto", castBuddy = string(narr ~= "character"); end
if ismember(castBuddy, ["on", "true"]), cfg.buddyChar = ch; else, cfg.buddyChar = ""; end
if strlength(cfg.mainChar) > 0 && strlength(cfg.buddyChar) == 0 && castMain == "character"
    cfg.mainPos = cfg.charPos;                                       % 1 人だけの代理モードは、いつもの位置のまま
end
end
