function [rgb, alpha, c] = characterThumb(id, H, opts)
% CHARACTERTHUMB  キャラクターの包みを、いつもの姿 (表情 neutral・腕は下) で 1 枚の絵にする (登場する人のタブの舞台とカード。0.25.0)
%
%   [rgb, alpha, c] = asl.characterThumb("msip", 240)     % 高さ H (px) に縮めた RGB (double 0〜1) と透明度 (double 0〜1)
%   [rgb, alpha] = asl.characterThumb("msip", 240, Mirror=true)   % 左右を反転した姿 (包みの noMirror の層、目と口などは元の向きのまま)
%
%   層は c.layers の順に重ねる (部品は canvas と同じ大きさの透過 PNG)。変種のある層は expressions.neutral の指定、
%   無ければ最初の変種 ("none" は描かない)。mark (ロゴのアニメ) は最初のコマ。id が "" なら、姿の無い役 (声だけ) の灰色のシルエット。

arguments
    id (1, 1) string
    H (1, 1) double = 240
    opts.Mirror (1, 1) logical = false   % 左右を反転した姿 (包みの noMirror の層、目と口などは元の向きのまま。0.29.0)
end
if strlength(id) == 0
    [rgb, alpha] = silhouette(600, 800); c = struct(id="", canvas=[600 800], feet=[300 790]);
    if H ~= 800, rgb = imresize(rgb, H / 800); alpha = min(max(imresize(alpha, H / 800), 0), 1); end
    return
end
[c, folder] = asl.loadCharacter(id);
cw = 600; ch = 800;
if isfield(c, "canvas") && numel(c.canvas) == 2, cw = c.canvas(1); ch = c.canvas(2); end
rgb = zeros(ch, cw, 3); alpha = zeros(ch, cw);
neutral = struct();
noMirror = strings(0, 1); if isfield(c, "noMirror"), noMirror = string(c.noMirror(:)); end
if isfield(c, "expressions") && isfield(c.expressions, "neutral"), neutral = c.expressions.neutral; end
layers = string(c.layers(:))';
for layer = layers
    if ~isfield(c.parts, layer), continue; end
    p = c.parts.(layer);
    if ischar(p) || isstring(p)
        file = string(p);
    else
        names = string(fieldnames(p))';
        if isempty(names), continue; end
        v = names(1);
        if isfield(neutral, layer), v = string(neutral.(layer)); end
        if v == "none" || ~isfield(p, v), if v == "none", continue; else, v = names(1); end, end
        file = string(p.(v));
    end
    if strlength(file) == 0, continue; end
    f = fullfile(folder, file);
    if ~isfile(f), continue; end
    try
        [I, ~, a] = imread(f);
    catch
        continue
    end
    if isempty(a), a = 255 * ones(size(I, 1), size(I, 2), "uint8"); end
    I = im2double(I); if size(I, 3) == 1, I = repmat(I, 1, 1, 3); end
    a = im2double(a);
    if ~isequal(size(a), [ch cw]), I = imresize(I, [ch cw]); a = imresize(a, [ch cw]); end
    if opts.Mirror && ~ismember(layer, noMirror), I = fliplr(I); a = fliplr(a); end
    if opts.Mirror && ismember(layer, noMirror) && isfield(c, "mirrorAxis") && isfield(c.mirrorAxis, layer)   % 軸 a で反転し直した層: 全体の反転と合わせて cw - 2a だけ右へ (asl-char.js の setFlip と同じ。0.33.0)
        d = round((cw - 2 * double(c.mirrorAxis.(layer))) * size(I, 2) / cw);
        I = shiftX(I, d); a = shiftX(a, d);
    end
    rgb = I .* a + rgb .* (1 - a);
    alpha = a + alpha .* (1 - a);
end
if H ~= ch
    s = H / ch;
    rgb = imresize(rgb, s); alpha = min(max(imresize(alpha, s), 0), 1);
end
end

function [rgb, a] = silhouette(cw, ch)
% 姿の無い役: 頭と肩のシルエット (灰色)
[X, Y] = meshgrid(1:cw, 1:ch);
head = ((X - cw / 2) / (0.17 * cw)).^2 + ((Y - 0.42 * ch) / (0.13 * ch)).^2 <= 1;
body = ((X - cw / 2) / (0.36 * cw)).^2 + ((Y - 0.95 * ch) / (0.33 * ch)).^2 <= 1 & Y > 0.62 * ch & Y <= 0.99 * ch;
a = double(head | body);
rgb = repmat(reshape([0.55 0.58 0.62], 1, 1, 3), ch, cw);
end

function X = shiftX(X, d)
% 横に d 画素ずらす (はみ出しは捨て、空いた所は 0)
if d == 0, return; end
Y = zeros(size(X), "like", X);
if d > 0, Y(:, 1 + d:end, :) = X(:, 1:end - d, :); else, Y(:, 1:end + d, :) = X(:, 1 - d:end, :); end
X = Y;
end
