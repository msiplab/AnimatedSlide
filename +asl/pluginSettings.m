function [items, defaults] = pluginSettings()
% PLUGINSETTINGS  組み込みのプラグインの設定 (plugin.json の settings) を、設定タブの項目と既定値にする
%
%   [items, defaults] = asl.pluginSettings()
%   items    : 設定タブの items と同じ 5 列のセル (名前・見出し・種類・選択肢・説明)。プラグインごとに見出し (plugin.json の name) を付ける
%   defaults : 構造体 (名前 → 既定値)。asl.defaultConfig が足す
%
%   plugin.json の settings の 1 項目: {name, label, kind, default, tip?, items?/values? (dropdown2), values? (dropdown), limits? (number)}
%   kind は設定タブと同じ (dropdown / dropdown2 / number / text / check / file (filter))。名前が …File なら project.json に相対パスで入る。名前は cfg のフィールド名 (ほかと重ならないこと)、
%   値は asl.exportViewer が timeline の config.<名前> にそのまま渡す (ページの page.js が読む)。
%   見出し・ラベル・選択肢・説明の英訳は plugins/<id>/i18n_en.csv (asl.tr が読む)。
%   設定はすべてアプリの画面から: プラグインの設定もこれで自動的に設定タブに出る。

items = cell(0, 5);
defaults = struct();
for p = asl.plugins()'
    if ~p.builtin || ~isfield(p.manifest, "settings") || isempty(p.manifest.settings), continue; end   % 設定の項目を足せるのは組み込みだけ
    S = p.manifest.settings;
    if ~iscell(S), S = num2cell(S); end
    items(end+1, :) = {"", asl.tr(string(getf(p.manifest, "name", p.id))), "header", [], ""}; %#ok<AGROW>
    for i = 1:numel(S)
        s = S{i};
        kind = string(s.kind);
        switch kind
            case "dropdown2", opt = {asl.tr(reshape(string(s.items), 1, [])), reshape(string(s.values), 1, [])};
            case "dropdown",  opt = reshape(string(s.values), 1, []);
            case "number",    opt = reshape(double(getf(s, "limits", [])), 1, []);
            case "file",      opt = {string(getf(s, "filter", "*.*"))};   % uigetfile のフィルタ (例 "*.png;*.jpg")
            otherwise,        opt = [];
        end
        tip = string(getf(s, "tip", ""));
        if strlength(tip) > 0, tip = asl.tr(tip); end
        items(end+1, :) = {string(s.name), asl.tr(string(s.label)), kind, opt, tip}; %#ok<AGROW>
        v = s.default;
        if ischar(v) || iscellstr(v), v = string(v); end
        defaults.(s.name) = v;
    end
end
end

function v = getf(s, name, default)
if isfield(s, name), v = s.(name); else, v = default; end
end
