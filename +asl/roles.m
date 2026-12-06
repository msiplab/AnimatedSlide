function r = roles(cfg)
% ROLES  設定から、舞台の 2 つの役 (メイン = プレゼンター、サブ = アシスタント) の姿と声を決める (0.24.0)
%
%   r = asl.roles(cfg)
%
%   姿と声は一対一ではない。メインとサブは両方でもどちらかでもよく、姿 (マスコット /
%   似顔絵 (線画) / 似顔絵 (生成)) と声は役ごとに独立に選べ、姿を出さなくても声だけ割り当てられる。
%
%   設定:
%     mainChar   メインの姿 (キャラクターの id。"" = 出さない)        mainVoice  "live" (自分で話す) / "takes" (吹き込み) / "synth" (音声合成)
%     buddyChar  サブの姿 (id。"" = 出さない)                          buddyVoice "synth" / "none" (声を出さない: 吹き出しだけ、質問もしない)
%     buddyAsks  サブが数枚ごとに学生の代わりに質問する (studentEvery 枚ごと。メインが自分で話すときだけ)
%     mainPos / mainScale、charPos / charScale (サブの位置と大きさ)
%     mainAppear "always" (いつも) / "char" (台本の @char main のあるスライドだけ姿を出す。ほかは声だけ。0.26.0)
%   姿はキャラクターの id か、character.json のあるフォルダ (資料と一緒に置く姿。asl.loadProject が project.json からの相対を直す)
%   声の中身: メインは設定の「声 (音声合成)」の ttsEngine・voice・rate (VoicedSlide と同じ)、サブは charVoiceEngine・charVoice・charRate
%   (asl.charVoiceConfig。空ならメインと同じ)。
%
%   r.narrator  ページ (timeline.config.narrator) と録画が見る、まとめた値: "character" (メインの声が音声合成で読む) /
%               "takes" (吹き込み) / "student" (メインは自分で話し、サブが質問する) / "presenter"
%   r.cast      timeline.config.cast = struct(main, buddy)。それぞれ struct(char, src, pos, scale, voice, shy) か [] (役なし)。
%               char = 包みの id (timeline の characters の名前)、src = 読む所 (id かフォルダ)。char が "" なら姿なし (声だけ)。
%               shy = true なら @char main のあるスライドだけ姿を出す (mainAppear = "char")
%   r.ids       使うキャラクターの id (姿のある役)。r.msgs: 注意 (無い id など)
%   r.mainChar, r.mainVoice, r.buddyChar, r.buddyVoiceOn, r.buddyAsks (実際に質問するか)

mainChar = clean(asl.getf(cfg, "mainChar", ""));
mainVoice = string(asl.getf(cfg, "mainVoice", "live"));
if ~ismember(mainVoice, ["live", "takes", "synth"]), mainVoice = "live"; end
buddyChar = clean(asl.getf(cfg, "buddyChar", ""));
buddyVoiceOn = string(asl.getf(cfg, "buddyVoice", "synth")) ~= "none";
buddyAsks = logical(asl.getf(cfg, "buddyAsks", false)) && buddyVoiceOn && mainVoice == "live";
msgs = strings(0, 1);
known = asl.listCharacters();
keys = struct(mainChar="", buddyChar="");
for nm = ["mainChar", "buddyChar"]
    id = eval(nm); %#ok<EVLDIR>
    keys.(nm) = id;
    if strlength(id) == 0, continue; end
    if isfile(fullfile(id, "character.json"))                % 資料と一緒に置いた姿 (フォルダ): 名前は包みの id
        try, c = jsondecode(asl.readText(fullfile(id, "character.json"))); keys.(nm) = string(c.id); catch, end
    elseif ~ismember(id, known.id)
        msgs(end+1) = sprintf("%s のキャラクター「%s」が一覧にありません (登場する人のタブで選び直してください)。", roleName(nm), id); %#ok<AGROW>
    end
end
shy = string(asl.getf(cfg, "mainAppear", "always")) == "char";
main = []; buddy = [];
if strlength(mainChar) > 0 || mainVoice ~= "live"
    main = struct(char=keys.mainChar, src=mainChar, pos=string(asl.getf(cfg, "mainPos", "outleft")), scale=asl.getf(cfg, "mainScale", 0.5), voice=mainVoice ~= "live", shy=shy && strlength(mainChar) > 0);
end
if strlength(buddyChar) > 0 || buddyVoiceOn
    buddy = struct(char=keys.buddyChar, src=buddyChar, pos=string(asl.getf(cfg, "charPos", "outright")), scale=asl.getf(cfg, "charScale", 0.5), voice=buddyVoiceOn, shy=false);
end
switch mainVoice
    case "synth", narrator = "character";
    case "takes", narrator = "takes";
    otherwise, if buddyAsks, narrator = "student"; else, narrator = "presenter"; end
end
ids = strings(0, 1);
if strlength(mainChar) > 0, ids(end+1) = mainChar; end
if strlength(buddyChar) > 0, ids(end+1) = buddyChar; end
r = struct(narrator=narrator, mainChar=mainChar, mainVoice=mainVoice, buddyChar=buddyChar, buddyVoiceOn=buddyVoiceOn, ...
    buddyAsks=buddyAsks, cast=struct(main=main, buddy=buddy), ids=unique(ids, "stable"), msgs=msgs);
end

function s = clean(v)
s = string(v);
if isempty(s) || ismember(s, ["(なし)", "(none)"]), s = ""; end
end

function s = roleName(nm)
if nm == "mainChar", s = "メイン (プレゼンター)"; else, s = "サブ (アシスタント)"; end
end
