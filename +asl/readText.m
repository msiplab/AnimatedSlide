function txt = readText(file)
% READTEXT  UTF-8 のテキストファイルを読む (絵文字など 4 バイトの文字も壊さない)
%
%   txt = asl.readText("web/viewer.js")      % string
%
%   MATLAB R2026b の fileread(file, Encoding="UTF-8") は、4 バイトの UTF-8 の文字 (🗣 U+1F5E3・🔒 U+1F512 などの
%   絵文字) を 0x1A (SUB) 1 文字に置き換えて読む (Windows・Linux とも)。そのまま書き出すと、1 ファイルの HTML などで
%   文字化けになった (「🗣 キャラクターが読む」の前)。バイト列を読んで native2unicode で直すと、サロゲートペアのまま読める。
%   先頭の BOM は外す。

fid = fopen(file, "r");
if fid < 0, error("asl:readText", "読めません: %s", file); end
c = onCleanup(@() fclose(fid));
b = fread(fid, "*uint8")';
if numel(b) >= 3 && isequal(b(1:3), uint8([239 187 191])), b = b(4:end); end
txt = string(native2unicode(b, "UTF-8"));
end
