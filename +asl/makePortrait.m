function [folder, info] = makePortrait(photo, opts)
% MAKEPORTRAIT  顔写真から似顔絵 (線画) のキャラクターの包みを作る (0.23.0)
%
%   folder = asl.makePortrait("me.jpg")                               % <asl.userCharactersDir>/portrait/
%   [folder, info] = asl.makePortrait("me.jpg", Id="muramatsu", Name="村松", Detail=0.6)
%
%   メイン (セリフを読む人の姿) に発表者の似顔絵を出す。線画は無い前提なので、
%   写真から MATLAB の中だけで線画を作る (写真は PC の外に出さない。写真そのものは保存しない)。
%   手順は MathWorks の例「Portrait Drawing Using Computer Vision and Robot Manipulator」(2018) と同じ考え:
%   顔を見つける (vision.CascadeObjectDetector) → 頭と肩に切り出す → 人だけにする (lazysnapping。顔の中・シャツを
%   前景、上と左右の端・首の左右を背景の目印に) → 肌のきめを消す (imguidedfilter) → 輪郭 (Canny) を人の内側だけ →
%   細線化 (bwskel) → 短い線を捨てる → シルエットを足して、同じ太さの線に描き直す。
%   包みは今のキャラクターと同じ形 (renderer "layered"、canvas 600×800、足元 (300, 790))。層は body (線画。人の形は
%   白く塗る)・eyes (open = 線画のまま / closed = まぶた)・mouth (closed = 線画のまま / half / open)。目と口の位置は
%   顔の中の口・両目の検出で、見つからなければ顔の枠からの比で決める (info.mouth・info.eyes。ずれたら手で直す)。
%   Detail (0〜1) は線の細かさ (Canny のしきい値。0 = すっきり、1 = 細かい)。

arguments
    photo (1, 1) string
    opts.Id (1, 1) string = "portrait"
    opts.Name (1, 1) string = ""
    opts.Detail (1, 1) double {mustBeBetween(opts.Detail, 0, 1)} = 0.5
    opts.BaseDir (1, 1) string = asl.userCharactersDir()
end
if ~isfile(photo), error("asl:portrait", "写真が見つかりません: %s", photo); end
if strlength(opts.Name) == 0, opts.Name = opts.Id; end
I = readUpright(photo);
if size(I, 3) == 1, I = repmat(I, 1, 1, 3); end

% --- 顔を見つけて、頭と肩に切り出す ---
s0 = 800 / size(I, 1);
det = vision.CascadeObjectDetector(MinSize=[60 60]);
bb = det(imresize(I, s0));
if isempty(bb), error("asl:portraitFace", "写真に顔が見つかりません。正面を向いて、顔が大きく写った写真を選んでください。"); end
[~, j] = max(bb(:, 3)); f = bb(j, :) / s0;                         % いちばん大きい顔 (元の画素)
cx = f(1) + f(3) / 2;
r = round([max(1, cx - 0.8 * f(3)), max(1, f(2) - 0.45 * f(4)), min(size(I, 2), cx + 0.8 * f(3)), min(size(I, 1), f(2) + 2.35 * f(4))]);
H = 780;                                                             % 足元 (790) から上に 780 画素
sc = H / (r(4) - r(2) + 1);
C = imresize(I(r(2):r(4), r(1):r(3), :), sc);
if size(C, 2) > 590, x0 = floor((size(C, 2) - 590) / 2); C = C(:, x0 + (1:590), :); r(1) = r(1) + x0 / sc; end
[H, W, ~] = size(C);
fb = [(f(1) - r(1)) * sc, (f(2) - r(2)) * sc, f(3) * sc, f(4) * sc];   % 顔の枠 (切り出した画像の中)

% --- 人だけにする ---
fore = false(H, W); back = false(H, W);
box = @(x1, y1, x2, y2) deal(max(1, round(y1)):min(H, round(y2)), max(1, round(x1)):min(W, round(x2)));
[yy, xx] = box(fb(1) + 0.3 * fb(3), fb(2) + 0.3 * fb(4), fb(1) + 0.7 * fb(3), fb(2) + 0.8 * fb(4)); fore(yy, xx) = true;   % 顔の中
[yy, xx] = box(0.25 * W, 0.93 * H, 0.75 * W, H); fore(yy, xx) = true;                                                   % シャツ
[yy, xx] = box(fb(1) + 0.35 * fb(3), fb(2) + 0.05 * fb(4), fb(1) + 0.65 * fb(3), fb(2) + 0.15 * fb(4)); fore(yy, xx) = true;   % 髪の生え際
back(1:max(1, round(0.04 * H)), :) = true;                                                                             % 上の端
[yy, xx] = box(1, 1, 0.06 * W, 0.78 * H); back(yy, xx) = true; [yy, xx] = box(0.94 * W, 1, W, 0.78 * H); back(yy, xx) = true;   % 肩より上の左右の端
[yy, xx] = box(1, 0.40 * H, 0.16 * W, 0.70 * H); back(yy, xx) = true; [yy, xx] = box(0.84 * W, 0.40 * H, W, 0.70 * H); back(yy, xx) = true;   % 首の左右
M = lazysnapping(C, superpixels(C, 1500), fore & ~back, back);
M = imfill(bwareafilt(M, 1), "holes");
M = imgaussfilt(double(M), 6) > 0.5;                                 % シルエットをなめらかに

% --- 線画 ---
G = imguidedfilter(im2double(rgb2gray(C)), NeighborhoodSize=[9 9], DegreeOfSmoothing=0.02);
th = 0.16 - 0.08 * opts.Detail;
E = edge(G, "canny", [0.4 * th, th], 2) & imerode(M, strel("disk", 10));
S = bwareaopen(bwskel(E, MinBranchLength=8), 30);
rim = bwperim(M); rim([1 end], :) = false; rim(:, [1 end]) = false; rim(end, :) = false;
L = imgaussfilt(double(imdilate(S | rim, strel("disk", 2))), 1.2) > 0.35;

% --- 口と目の位置 (切り出した画像の中) ---
[mouth, eyes, how] = facePoints(C, fb);
info = struct(id=opts.Id, face=fb, mouth=mouth, eyes=eyes, found=how, detail=opts.Detail);

% --- 包みを書く (canvas 600×800、足元 (300, 790)) ---
cw = 600; ch = 800; ox = round((cw - W) / 2); oy = 790 - H;
place = @(A) placeIn(A, cw, ch, ox, oy);
ink = uint8([34 34 34]);
body = zeros(ch, cw, 4, "uint8");
Mi = place(M); Li = place(L);
for k = 1:3, body(:, :, k) = uint8(255 * Mi) .* uint8(~Li) + ink(k) * uint8(Li); end
body(:, :, 4) = uint8(255 * (Mi | Li));
off = [ox oy];
folder = fullfile(opts.BaseDir, opts.Id);
pd = fullfile(folder, "parts"); if ~isfolder(pd), mkdir(pd); end
writePart(fullfile(pd, "body.png"), body);
empty = zeros(ch, cw, 4, "uint8");
writePart(fullfile(pd, "eyes_open.png"), empty);
ey = eyes; ey(:, 1:2) = ey(:, 1:2) + off;                          % 中心だけを canvas の位置に
writePart(fullfile(pd, "eyes_closed.png"), drawEyesClosed(empty, ey, ink));
writePart(fullfile(pd, "mouth_closed.png"), empty);
mo = mouth; mo(1:2) = mo(1:2) + off;
writePart(fullfile(pd, "mouth_half.png"), drawMouth(empty, mo, 0.22, ink));
writePart(fullfile(pd, "mouth_open.png"), drawMouth(empty, mo, 0.42, ink));

c = asl.characterTemplate(opts.Id, opts.Name);
c.kind = "portrait";                                                 % 似顔絵 (メインの姿。asl.listCharacters の kind)
c.facing = "front";                                                  % 正面の絵: 2 人の舞台で左にいても反転しない (plugins/cast/page.js)
c.layers = ["body", "eyes", "mouth"];
c.groups = struct(eyes="body", mouth="body");                        % 頭の層が無いので、目と口はからだと一緒に動く
c.pivots = struct(head=[300 oy + round(fb(2) + fb(4) / 2)], body=[300 790]);
c.parts = struct(body="parts/body.png", ...
    eyes=struct(open="parts/eyes_open.png", closed="parts/eyes_closed.png"), ...
    mouth=struct(closed="parts/mouth_closed.png", half="parts/mouth_half.png", open="parts/mouth_open.png"));
c.expressions = struct(neutral=struct(eyes="open", mouth="closed"));
c.idle = struct(blink=struct(every=[2.5 6], dur=0.13), breathe=struct(amp=0.006, period=3.4));
c.ground = 790;
c.personality = "";
fid = fopen(fullfile(folder, "character.json"), "w", "n", "UTF-8");
fprintf(fid, "%s", jsonencode(c, PrettyPrint=true)); fclose(fid);
end

function I = readUpright(file)
% 写真の向き (EXIF の Orientation) どおりに立てて読む (スマートフォンの写真は横に寝ていることがある)
I = imread(file);
try
    o = imfinfo(file).Orientation;
    switch o
        case 3, I = rot90(I, 2);
        case 6, I = rot90(I, -1);
        case 8, I = rot90(I, 1);
    end
catch
end
end

function [mouth, eyes, how] = facePoints(C, fb)
% 口 [x y 幅 高さ(中心)] と両目 [x y 幅 高さ; …] (中心)。検出できなければ顔の枠からの比
how = "ratio";
mouth = [fb(1) + 0.5 * fb(3), fb(2) + 0.80 * fb(4), 0.36 * fb(3), 0.10 * fb(4)];
eyes = [fb(1) + 0.31 * fb(3), fb(2) + 0.42 * fb(4), 0.20 * fb(3), 0.08 * fb(4);
        fb(1) + 0.69 * fb(3), fb(2) + 0.42 * fb(4), 0.20 * fb(3), 0.08 * fb(4)];
try
    dm = vision.CascadeObjectDetector("Mouth", MergeThreshold=12, UseROI=true);
    roi = round([fb(1) + 0.2 * fb(3), fb(2) + 0.62 * fb(4), 0.6 * fb(3), 0.38 * fb(4)]);
    b = dm(C, clipRoi(roi, C));
    if ~isempty(b)
        c = [b(:, 1) + b(:, 3) / 2, b(:, 2) + 0.2 * b(:, 4)];             % 口の検出の枠は唇の下 (あご寄り) まで入るので、上寄りを唇の合わせ目に
        [~, i] = min(vecnorm(c - mouth(1:2), 2, 2));
        mouth = [c(i, :), 0.8 * b(i, 3), b(i, 4)];
        how = "mouth";
    end
    de = vision.CascadeObjectDetector("EyePairBig", UseROI=true);
    roi = round([fb(1), fb(2) + 0.2 * fb(4), fb(3), 0.4 * fb(4)]);
    b = de(C, clipRoi(roi, C));
    if ~isempty(b)
        [~, i] = max(b(:, 3)); b = b(i, :);
        y = b(2) + b(4) / 2; w = 0.32 * b(3);
        eyes = [b(1) + 0.22 * b(3), y, w, 0.5 * b(4); b(1) + 0.78 * b(3), y, w, 0.5 * b(4)];
        how = how + "+eyes";
    end
catch
end
end

function r = clipRoi(r, C)
r(1) = max(1, r(1)); r(2) = max(1, r(2));
r(3) = min(size(C, 2) - r(1), r(3)); r(4) = min(size(C, 1) - r(2), r(4));
end

function B = placeIn(A, cw, ch, ox, oy)
B = false(ch, cw);
B(oy + (1:size(A, 1)), ox + (1:size(A, 2))) = A;
end

function A = drawMouth(A, m, openRatio, ink)
% 開いた口: 暗い楕円 (縁は線の色)。m = [中心 x, 中心 y, 幅, 高さ]
[X, Y] = meshgrid(1:size(A, 2), 1:size(A, 1));
rx = m(3) / 2; ry = max(3, openRatio * m(3) / 2);
inside = ((X - m(1)) / rx).^2 + ((Y - m(2)) / ry).^2 <= 1;
edgeM = inside & ~imerode(inside, strel("disk", 3));
fill = uint8([80 30 30]);
for k = 1:3, A(:, :, k) = uint8(inside & ~edgeM) * fill(k) + uint8(edgeM) * ink(k); end
A(:, :, 4) = uint8(255 * inside);
end

function A = drawEyesClosed(A, eyes, ink)
% 閉じた目: 目の線を白で隠し、下向きの弧 (まぶた) を描く
[X, Y] = meshgrid(1:size(A, 2), 1:size(A, 1));
cover = false(size(A, 1), size(A, 2)); lid = cover;
for i = 1:size(eyes, 1)
    e = eyes(i, :); rx = 0.75 * e(3); ry = max(5, 1.1 * e(4));          % 目尻の線まで隠す
    cover = cover | (((X - e(1)) / rx).^2 + ((Y - e(2)) / ry).^2 <= 1);
    t = linspace(0, pi, 400);                                           % 点を多くして途切れない線に
    px = e(1) - 0.5 * e(3) * cos(t); py = e(2) + 0.25 * e(4) * sin(t);   % 下に少しふくらむ弧
    for j = 1:numel(t), lid(max(1, min(end, round(py(j)))), max(1, min(size(A, 2), round(px(j))))) = true; end
end
lid = imgaussfilt(double(imdilate(lid, strel("disk", 3))), 1.2) > 0.35;   % 線画と同じくらいの太さ
for k = 1:3, A(:, :, k) = uint8(cover & ~lid) * 255 + uint8(lid) * ink(k); end
A(:, :, 4) = uint8(255 * (cover | lid));
end

function writePart(file, A)
imwrite(A(:, :, 1:3), file, Alpha=A(:, :, 4));
end
