function html = pageHtml(html, href)
% PAGEHTML  web/index.html の <script> と <link rel="stylesheet"> を asl.webScripts の並びで入れ直す
%
%   html = asl.pageHtml(html)                     % そのままの相対パス
%   html = asl.pageHtml(html, @(rel) "asl/" + rel) % 置き場所を変える (共通フォルダの形など)
%   web/index.html の <script src> と viewer.css の <link> は消してから、</body> の前に JS を、</head> の前に CSS を並べ直す。

arguments
    html string
    href function_handle = @(rel) rel
end
[js, css] = asl.webScripts();
html = regexprep(html, '[ \t]*<script src="[^"]*"></script>\r?\n?', '');
html = regexprep(html, '[ \t]*<link rel="stylesheet" href="viewer\.css">\r?\n?', '');
links = strjoin(string(arrayfun(@(c) '<link rel="stylesheet" href="' + href(c.rel) + '">', css, UniformOutput=false)), newline);
tags = strjoin(string(arrayfun(@(j) '<script src="' + href(j.rel) + '"></script>', js, UniformOutput=false)), newline);
html = replace(html, "</head>", links + newline + "</head>");
html = replace(html, "</body>", tags + newline + "</body>");
end
