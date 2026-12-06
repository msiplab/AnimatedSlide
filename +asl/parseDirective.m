function d = parseDirective(line)
% PARSEDIRECTIVE  台本の @ 行 (AnimatedSlide の指示) を分解する
%
%   d = asl.parseDirective('@cue mark:1 expr=thinking say="ここが山場です" act=point')
%   d.kind = "cue", d.pos = ["mark:1"], d.args = struct(expr="thinking", say="ここが山場です", act="point")
%
%   書式: @種類 位置引数… 名前=値 名前="空白を含む値"
%   種類: char / expr / say / cue / chart / wait / hide (asl.readDirectives が抜き出すもの)
%   @say は、名前=値 でない残りの語をつないで d.args.text にする (セリフは空白を含むため)。
%   値の中の \" は " にする。空の行や @ で始まらない行は d = [] を返す。

arguments
    line string
end
d = [];
ln = strtrim(line);
m = regexp(ln, '^@([A-Za-z][A-Za-z0-9_]*)\s*(.*)$', 'tokens', 'once');
if isempty(m), return; end
kind = lower(m(1));
rest = m(2);
d = struct(kind=kind, pos=strings(0, 1), args=struct(), raw=ln);

% 語に分ける: 名前="…" / 名前=値 / 単独の語。"…" の中の空白は分けない
words = tokenize(rest);
textWords = strings(0, 1);
for i = 1:numel(words)
    w = words(i);
    nv = regexp(w, '^([A-Za-z][A-Za-z0-9_]{0,62})=(.*)$', 'tokens', 'once');   % 構造体のフィールド名にできる名前だけ (先頭は英字、63 文字まで)
    if ~isempty(nv)                              % 名前=値
        d.args.(nv(1)) = unquote(nv(2));
    elseif kind == "say" || (kind == "cue" && ~isempty(d.pos))
        textWords(end+1) = unquote(w); %#ok<AGROW>   % @say の本文 / @cue の位置の後の語 (= say)
    else
        v = unquote(w);
        if strlength(v) > 0, d.pos(end+1, 1) = v; end
    end
end
if kind == "say"                                  % @say の本文: 名前=値 以外の語をつなぐ (日本語は詰め、英数字の間は空白)
    d.args.text = joinWords([d.pos; textWords]);
    d.pos = strings(0, 1);
elseif kind == "cue" && ~isempty(textWords)       % @cue mark:1 "…" は say= と同じ扱い
    if ~isfield(d.args, "say"), d.args.say = joinWords(textWords); end
end
end

function words = tokenize(s)
% 空白で区切る。ただし "…" の中 (\" を含む) は 1 つの語にし、名前="…" も 1 つの語にする
words = strings(0, 1);
c = char(s); i = 1; n = numel(c); cur = ''; inQ = false;
while i <= n
    ch = c(i);
    if inQ
        if ch == '\' && i < n && c(i+1) == '"'
            cur(end+1:end+2) = '\"'; i = i + 2; continue
        end
        cur(end+1) = ch; %#ok<AGROW>
        if ch == '"', inQ = false; end
    elseif ch == '"'
        inQ = true; cur(end+1) = ch; %#ok<AGROW>
    elseif isspace(ch)
        if ~isempty(cur), words(end+1, 1) = string(cur); cur = ''; end %#ok<AGROW>
    else
        cur(end+1) = ch; %#ok<AGROW>
    end
    i = i + 1;
end
if ~isempty(cur), words(end+1, 1) = string(cur); end
end

function s = unquote(s)
s = string(s);
if strlength(s) >= 2 && startsWith(s, """") && endsWith(s, """")
    s = extractBetween(s, 2, strlength(s) - 1);
    s = replace(s, '\"', '"');
end
end

function t = joinWords(words)
t = "";
for w = words(:)'
    if w == "", continue; end
    if strlength(t) > 0
        a = char(extractAfter(t, strlength(t) - 1)); b = char(extractBefore(w, 2));
        if a < 128 || b < 128, t = t + " "; end
    end
    t = t + w;
end
end
