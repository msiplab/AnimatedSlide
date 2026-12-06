function d = userCharactersDir()
% USERCHARACTERSDIR  利用者が描いたキャラクターを置くフォルダ (同期されない場所)
%
%   d = asl.userCharactersDir()
%   Windows: %LOCALAPPDATA%\asl\characters、ほか: ~/.local/share/asl/characters

if ispc
    d = fullfile(string(getenv("LOCALAPPDATA")), "asl", "characters");
else
    d = fullfile(string(getenv("HOME")), ".local", "share", "asl", "characters");
end
if ~isfolder(d), mkdir(d); end
end
