function d = userPluginsDir()
% USERPLUGINSDIR  利用者が足すプラグイン (宣言だけ = @ 行のひな形と画像) を置くフォルダ (同期されない場所)
%
%   d = asl.userPluginsDir()
%   Windows: %LOCALAPPDATA%\asl\plugins、ほか: ~/.local/share/asl/plugins。環境変数 ASL_PLUGINS_DIR があればそこ (テスト用)
%   アプリの「プラグイン」のタブの［取り込む…］がここにコピーする。

e = string(getenv("ASL_PLUGINS_DIR"));
if strlength(e) > 0
    d = e;
elseif ispc
    d = fullfile(string(getenv("LOCALAPPDATA")), "asl", "plugins");
else
    d = fullfile(string(getenv("HOME")), ".local", "share", "asl", "plugins");
end
if ~isfolder(d), mkdir(d); end
end
