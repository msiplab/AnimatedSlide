function [S, T, anchors, found] = readTexNarration(pdfFile, nSlides, pdfdetach)
% READTEXNARRATION  tex に書いたセリフと @ 行を PDF (の添付ファイル) から読む
%
%   [S, T, anchors, found] = asl.readTexNarration("tutorial.pdf", nSlides)
%
%   aslnarration.sty / s2vnarration.sty で書いたものを読む。
%     S       : セリフ table (slc.emptyScript と同じ。text = 日本語、textEn = 英語)
%     T       : @ 行の table (asl.readDirectives と同じ列。slide, order, kind, pos, args, raw)
%     anchors : \pointhere の位置 table (page, name, x, y。ページ比率)
%     found   : PDF か横の .s2v にセリフがあったか
%
%   読むのは SlideCore の slc.readPdfNarration (Poppler の pdfdetach。なければ PDF の横の <名前>.s2v)。
%   言語 "asl" の行 (その 4 番目の返り値) が AnimatedSlide の @ 行 (書いた順に 1 行ずつ)。0.7.0 までは .s2v を自前で読んでいた。

arguments
    pdfFile string
    nSlides double
    pdfdetach string = "pdfdetach"
end
T = emptyDirectives();
[S, anchors, found, X] = slc.readPdfNarration(pdfFile, nSlides, pdfdetach);   % ja / en 以外の言語の行は X に
X = X(X.lang == "asl", :);
for i = 1:height(X)
    d = asl.parseDirective(X.text(i));
    if isempty(d), continue; end
    T(end+1, :) = {X.page(i), X.order(i), d.kind, {d.pos}, {d.args}, d.raw}; %#ok<AGROW>
end
S.text = strtrim(regexprep(S.text, '\s+', ' '));
S.textEn = strtrim(regexprep(S.textEn, '\s+', ' '));
end

function T = emptyDirectives()
T = table(zeros(0, 1), zeros(0, 1), strings(0, 1), cell(0, 1), cell(0, 1), strings(0, 1), ...
    VariableNames=["slide", "order", "kind", "pos", "args", "raw"]);
end
