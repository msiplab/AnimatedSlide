function [name, title] = distName(cfg)
% DISTNAME  動画・配布物のファイル名と題 (設定の［題名］。空なら PDF の名前)
%
%   [name, title] = asl.distName(cfg)
%   name  : ファイル名に使う形 (\ / : * ? " < > | を _ に。拡張子なし)
%   title : 題 (.aslpres の manifest・HTML の <title>)。cfg.distTitle そのまま
%   ［🎬 発表を録画する］(<出力先>/<name>.mp4 と .html) と［📦 配布用に書き出し］(<出力先>/dist/<name>.*) が使う。

title = strtrim(string(cfg.distTitle));
if strlength(title) == 0
    [~, title] = fileparts(cfg.pdfFile);
    title = string(title);
end
name = regexprep(title, '[\\/:*?"<>|]', "_");
end
