function saveProject(file, cfg)
% SAVEPROJECT  設定を project.json に保存する (slc.saveProject と同じ形)
%
%   asl.saveProject("lecture_project.json", cfg)
%
%   姿 (mainChar / buddyChar) に、project.json と同じフォルダの下のフォルダ (character.json のある所) を選んでいるときは、
%   project.json からの相対パス (区切りは /) で書く。asl.loadProject が絶対パスに戻す。前は絶対パスのまま書いていて、
%   別の PC やフォルダの写しで似顔絵が見つからなかった (2026-10-25、チュートリアルの設定を画面から保存して発覚)。

base = string(fileparts(slc.toAbs(file)));
for nm = ["mainChar", "buddyChar"]
    if ~isfield(cfg, nm), continue; end
    v = string(cfg.(nm));
    if strlength(v) == 0 || ~isfile(fullfile(v, "character.json")), continue; end   % 一覧の id (msip など) はそのまま
    a = string(slc.toAbs(v)); b = base + filesep;
    if ispc, under = startsWith(lower(a), lower(b)); else, under = startsWith(a, b); end
    if under, cfg.(nm) = replace(extractAfter(a, strlength(b)), "\", "/"); end
end
slc.saveProject(file, cfg);
end
