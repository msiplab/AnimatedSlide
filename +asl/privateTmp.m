function d = privateTmp(action)
% PRIVATETMP  発表中の一時ファイル (マイクの切れ端・文字起こし) を置く、同期されない非公開のフォルダ
%
%   d = asl.privateTmp()          % 作って (Linux/macOS は 700) パスを返す
%   asl.privateTmp("wipe")        % 中身ごと消す
%
%   Windows: %LOCALAPPDATA%\asl\tmp\<pid>、ほか: ~/.local/share/asl/tmp/<pid>。
%   MATLAB Drive・OneDrive などの同期フォルダには置かない。

arguments
    action string = "make"
end
if ispc
    base = fullfile(string(getenv("LOCALAPPDATA")), "asl", "tmp");
else
    base = fullfile(string(getenv("HOME")), ".local", "share", "asl", "tmp");
end
d = fullfile(base, sprintf("%d", matlabProcessID));
switch action
    case "make"
        if ~isfolder(d), mkdir(d); end
        if ~ispc, system(sprintf('chmod 700 "%s"', d)); end
    case "wipe"
        if isfolder(d), rmdir(d, "s"); end
    otherwise
        error("asl:privateTmp", "未知の操作です: %s", action);
end
end
