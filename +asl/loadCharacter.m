function [c, folder] = loadCharacter(idOrFolder)
% LOADCHARACTER  キャラクターの包み (character.json) を読む
%
%   [c, folder] = asl.loadCharacter("msip")                  % characters/msip か利用者のフォルダ
%   [c, folder] = asl.loadCharacter("/path/to/mychar")       % character.json のあるフォルダ
%
%   c は jsondecode の結果に、足りない項目 (layers, expressions, actions, idle, lipsync, pivots) を既定で補ったもの。
%   見つからなければ asl:character のエラー。

arguments
    idOrFolder string
end
folder = "";
if isfolder(idOrFolder) && isfile(fullfile(idOrFolder, "character.json"))
    folder = slc.toAbs(idOrFolder);
else
    T = asl.listCharacters();
    i = find(T.id == idOrFolder, 1);
    if ~isempty(i), folder = T.folder(i); end
end
if folder == ""
    error("asl:character", "キャラクターが見つかりません: %s", idOrFolder);
end
c = jsondecode(asl.readText(fullfile(folder, "character.json")));
d = asl.characterTemplate(string(c.id), "");
for f = ["layers", "expressions", "actions", "idle", "lipsync", "pivots", "canvas", "feet", "groups"]
    if ~isfield(c, f) || isempty(c.(f)), c.(f) = d.(f); end
end
asl.validateCharacter(c, folder);
end
