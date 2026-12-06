function P = plugins(opts)
% PLUGINS  組み込みのプラグインの一覧 (plugins/*/plugin.json)
%
%   P = asl.plugins()              % 構造体配列: id, dir, directives (string), layer, matlab, js (string), css (string), order,
%                                  %   builtin (組み込みか), type ("code" / "preset"), manifest, addon (アドオンの id。組み込み・利用者のフォルダは "")
%   P = asl.plugins(Refresh=true)  % 読み直す
%
%   並び順は plugin.json の order (小さい順。無ければ 100) → id。ページの JS もこの順に読み込み、onSlide / onStep もこの順に呼ぶ。
%   コードを含むプラグインは組み込み (AnimatedSlide/plugins) だけ。利用者のプラグイン
%   (asl.userPluginsDir) は宣言だけ ("type": "preset" = @ 行のひな形。asl.PresetPlugin) か、MATLAB のコード ("type": "matlab"。
%   asl.LivePlugin。MATLAB で動かすときだけ、アプリで許可したもの = asl.pluginApproval)。ページの JS・CSS は無視して知らせ、
%   組み込みと同じ id・同じ @ 行の語のものは使わない。
%   アドオン (slc.addons。SlideCore 0.19.0) の plugins/ も、利用者のプラグインと同じ扱いで読む (利用者のフォルダの後)。

arguments
    opts.Refresh logical = false
end
persistent cache
if ~isempty(cache) && ~opts.Refresh, P = cache; return; end
root = asl.appRoot();
P = repmat(struct(id="", dir="", directives=strings(1, 0), layer="", matlab="", js=strings(1, 0), css=strings(1, 0), order=100, ...
    builtin=true, type="code", manifest=struct(), addon=""), 0, 1);
builtinFiles = dir(fullfile(root, "plugins", "*", "plugin.json"));
userFiles = dir(fullfile(asl.userPluginsDir(), "*", "plugin.json"));
addonOf = strings(numel(builtinFiles) + numel(userFiles), 1);
for a = slc.addons(App="AnimatedSlide")'          % アドオンのプラグイン (利用者のプラグインと同じ扱い)
    af = dir(fullfile(a.folder, "plugins", "*", "plugin.json"));
    userFiles = [userFiles; af]; %#ok<AGROW>
    addonOf = [addonOf; repmat(a.id, numel(af), 1)]; %#ok<AGROW>
end
files = [builtinFiles; userFiles];
for i = 1:numel(files)
    d = files(i);
    isBuiltin = i <= numel(builtinFiles);
    try
        m = jsondecode(asl.readText(fullfile(d.folder, d.name)));
    catch err
        warning("asl:plugin", "plugin.json を読めません (%s): %s", d.folder, err.message); continue
    end
    if ~isfield(m, "id"), warning("asl:plugin", "plugin.json に id がありません: %s", d.folder); continue; end
    e = struct(id=string(m.id), dir=string(d.folder), directives=reshape(string(get(m, "directives", {})), 1, []), ...
        layer=string(get(m, "layer", "foreground")), matlab=string(get(m, "matlab", "")), ...
        js=reshape(string(get(get(m, "page", struct()), "js", {})), 1, []), css=reshape(string(get(get(m, "page", struct()), "css", {})), 1, []), ...
        order=double(get(m, "order", 100)), builtin=isBuiltin, type=string(get(m, "type", "code")), manifest=m, addon=addonOf(i));
    if ~isBuiltin                                   % 利用者のプラグイン: 宣言だけ (preset) か MATLAB のコード (matlab)。ページの JS・CSS は持てない
        if ~isempty(e.js) || ~isempty(e.css) || (e.type ~= "matlab" && strlength(e.matlab) > 0)
            warning("asl:pluginCode", "利用者のプラグイン %s のページの JS・CSS (と preset の matlab) は使いません: %s", e.id, d.folder);
        end
        if e.type ~= "matlab", e.type = "preset"; e.matlab = ""; end
        e.js = strings(1, 0); e.css = strings(1, 0);
        if any([P.id] == e.id) || any(ismember(e.directives, [P.directives, P.id, "char", "expr", "say", "cue", "wait", "hide"])) ...
                || any(ismember(e.id, [P.directives]))
            warning("asl:pluginClash", "利用者のプラグイン %s は、組み込みと id か @ 行の語が重なるので使いません: %s", e.id, d.folder); continue
        end
    end
    [~, folderName] = fileparts(d.folder);
    if e.id ~= string(folderName)
        warning("asl:plugin", "plugin.json の id (%s) がフォルダの名前と違います: %s", e.id, d.folder);
    end
    P(end+1, 1) = e; %#ok<AGROW>
end
if ~isempty(P)
    [~, ord] = sortrows(table([P.order]', [P.id]'), [1 2]);
    P = P(ord);
end
cache = P;
end

function v = get(s, name, default)
if isstruct(s) && isfield(s, name), v = s.(name); else, v = default; end
end
