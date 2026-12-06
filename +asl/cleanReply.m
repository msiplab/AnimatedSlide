function t = cleanReply(t, maxChars)
% CLEANREPLY  LLM の返事を吹き出し・音声向けに整える (Markdown・引用符・改行を除き、文の切れ目で切る)
%
%   t = asl.cleanReply(text, 60)

arguments
    t string
    maxChars double = 60
end
t = string(t);
t = regexprep(t, '```.*?```', '');
t = regexprep(t, '[*_`#>]+', '');
t = regexprep(t, '^\s*[-・]\s*', '');
t = regexprep(t, '^[「"''\s]+|[」"''\s]+$', '');
t = regexprep(t, '\s*\n+\s*', ' ');
t = strtrim(t);
if strlength(t) <= maxChars, return; end
% 文の終わりで切る
c = char(t);
ends = find(ismember(c, '。！？.!?'));
ok = ends(ends <= maxChars);
if ~isempty(ok)
    t = string(c(1:ok(end)));
else
    t = string(c(1:maxChars)) + "…";
end
end
