function T = listCharacters()
% LISTCHARACTERS  使えるキャラクター (既成 characters/ と、利用者が描いたもの、アドオンの characters/) の一覧
%
%   T = asl.listCharacters()    % table (id, name, folder, builtin, kind, style)。kind = "portrait" (似顔絵) / "character" (マスコット)、
%                                 style = "lineart" (asl.makePortrait の線画) / "anime" (asl.makeAnimePortrait の生成) / "" (マスコット)

root = asl.appRoot();
dirs = [string(fullfile(root, "characters")), string(asl.userCharactersDir()), slc.addonDirs("characters", "AnimatedSlide")'];   % アドオンのキャラクターも (slc.addons)
builtin = [true, false(1, numel(dirs) - 1)];
T = table(strings(0, 1), strings(0, 1), strings(0, 1), false(0, 1), strings(0, 1), strings(0, 1), VariableNames=["id", "name", "folder", "builtin", "kind", "style"]);
for i = 1:numel(dirs)
    if ~isfolder(dirs(i)), continue; end
    d = dir(dirs(i));
    for e = d(:)'
        if ~e.isdir || startsWith(e.name, "."), continue; end
        f = fullfile(e.folder, e.name, "character.json");
        if ~isfile(f), continue; end
        try
            c = jsondecode(asl.readText(f));
            name = string(e.name);
            if isfield(c, "name") && strlength(string(c.name)) > 0, name = string(c.name); end
            if slc.uiLang() == "en" && isfield(c, "nameEn") && strlength(string(c.nameEn)) > 0, name = string(c.nameEn); end   % 英語の画面では英語の名前 (0.17.0)
            kind = "character"; if isfield(c, "kind"), kind = string(c.kind); end
            style = ""; if isfield(c, "style"), style = string(c.style); elseif kind == "portrait", style = "lineart"; end
            T(end+1, :) = {string(e.name), name, string(fullfile(e.folder, e.name)), builtin(i), kind, style}; %#ok<AGROW>
        catch
        end
    end
end
end
