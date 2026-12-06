function v = getf(s, name, default)
% GETF  構造体のフィールドを読む (無ければ既定値)
%
%   v = asl.getf(args, "fit", "cover")
%   プラグインの @ 行の引数 (名前=値の構造体) や、古い timeline / project.json に無い項目を読むときに。

if isstruct(s) && isfield(s, name), v = s.(name); else, v = default; end
end
