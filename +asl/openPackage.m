function [P, folder] = openPackage(file, opts)
% OPENPACKAGE  配布用のコンテンツファイル .aslpres を展開して発表窓を開く
%
%   P = asl.openPackage("talk.aslpres")
%   [P, folder] = asl.openPackage("talk.aslpres", Open=false)     % 展開だけ (folder に timeline.json がある)
%
%   展開先は利用者のフォルダ (Linux: ~/.local/share/asl/packages/<名前>-<大きさ>-<更新時刻>)。
%   同じファイルなら 2 回目からは展開しない。Dir= で展開先を指定できる。

arguments
    file string
    opts.Fullscreen logical = true
    opts.Monitor double = NaN
    opts.Open logical = true
    opts.Dir string = ""
end
file = slc.toAbs(file);
if ~isfile(file), error("asl:noPackage", "ファイルがありません: %s", file); end
folder = opts.Dir;
if strlength(folder) == 0
    info = dir(file);
    [~, name] = fileparts(file);
    key = sprintf("%s-%d-%d", regexprep(name, '[^\w\-]', '_'), info.bytes, round(info.datenum * 86400));
    folder = fullfile(fileparts(asl.userCharactersDir()), "packages", key);
end
if ~isfile(fullfile(folder, "timeline.json"))
    if isfolder(folder) && strlength(opts.Dir) == 0, rmdir(folder, "s"); end   % 消すのは自分の展開先 (packages/) だけ。渡されたフォルダは消さない
    if ~isfolder(folder), mkdir(folder); end
    unzip(file, folder);
end
if ~isfile(fullfile(folder, "timeline.json"))
    error("asl:badPackage", "timeline.json が入っていません (AnimatedSlide の .aslpres ではないようです): %s", file);
end
cfg = asl.defaultConfig();
cfg.recordSession = false;
P = asl.Presenter(folder, cfg, Fullscreen=opts.Fullscreen, Monitor=opts.Monitor, Open=opts.Open);
end
