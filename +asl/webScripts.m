function [js, css] = webScripts()
% WEBSCRIPTS  発表画面のページが読むファイルの並び (ここ 1 か所で決める)
%
%   [js, css] = asl.webScripts()
%   js, css : 構造体配列 (src: 元のファイルの絶対パス, rel: ページから見た相対パス。例 "plugins/chart/page.js")
%
%   並び: viewer.js → asl-char.js (キャラクターの描き方) → asl-narr.js → 組み込みのプラグインの JS (asl.plugins の順。cast → chart) → asl-input.js。
%   CSS: viewer.css → プラグインの CSS。asl.exportViewer・asl.exportStandalone・tools/buildPwa が使う (asl.pageHtml でタグにする)。
%   0.9.0 まではこの並びを 4 か所 (web/index.html・exportViewer・exportStandalone・buildPwa) に別々に書いていた。

root = asl.appRoot();
web = fullfile(root, "web");
mk = @(src, rel) struct(src=string(src), rel=string(rel));
js = [mk(fullfile(web, "viewer.js"), "viewer.js"); mk(fullfile(web, "asl-char.js"), "asl-char.js"); mk(fullfile(web, "asl-narr.js"), "asl-narr.js")];
css = mk(fullfile(web, "viewer.css"), "viewer.css");
for p = asl.plugins()'
    [~, id] = fileparts(p.dir);
    for f = p.js, js(end+1, 1) = mk(fullfile(p.dir, f), "plugins/" + id + "/" + f); end %#ok<AGROW>
    for f = p.css, css(end+1, 1) = mk(fullfile(p.dir, f), "plugins/" + id + "/" + f); end %#ok<AGROW>
end
js(end+1, 1) = mk(fullfile(web, "asl-input.js"), "asl-input.js");
end
