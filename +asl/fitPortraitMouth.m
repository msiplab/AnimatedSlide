function info = fitPortraitMouth(folder, opts)
% FITPORTRAITMOUTH  似顔絵 (生成) の口の層を、元の絵の閉じた口の幅に合わせる (0.27.0)
%
%   info = asl.fitPortraitMouth(folder)     % folder = 包み (parts/body.png・mouth_half.png・mouth_open.png)
%
%   拡散モデルは口を開けた絵で口を小さく (または大きく) 描き直すことがある (チュートリアルの似顔絵で、閉じた口 95 px に対し開いた口 56 px)。話すと口が急に細くなり、層の外に
%   元の口の線の端が残る。そこで、元の絵 (body) の口の幅を、層のあたりで周りの肌の色から離れた横長の塊として測り、
%   開いた口の層の幅との比 k で 2 つの口の層を口の中心から 横 k 倍・縦 sqrt(k) 倍にする (k は 0.6〜2)。
%   比が opts.Tolerance (既定 0.15) の中なら何もしない。asl.makeAnimePortrait が包みを書いた後に呼ぶ。
%   info: struct(baseWidth, mouthWidth, k, changed)

arguments
    folder (1, 1) string
    opts.Tolerance (1, 1) double = 0.15
end
pd = fullfile(folder, "parts");
B = im2double(imread(fullfile(pd, "body.png")));
[Io, ~, ao] = imread(fullfile(pd, "mouth_open.png")); Io = im2double(Io); ao = im2double(ao);
info = struct(baseWidth=NaN, mouthWidth=NaN, k=1, changed=false);
[r, c] = find(ao > 0.5);
if isempty(r), return; end
[h, w, ~] = size(B);
x0 = max(1, min(c) - 30); x1 = min(w, max(c) + 30); y0 = max(1, min(r) - 15); y1 = min(h, max(r) + 15);
skin = median(reshape(B(y0:y1, x0:x1, :), [], 3));
[wb, ~] = blobWidth(B(y0:y1, x0:x1, :), true(y1 - y0 + 1, x1 - x0 + 1), skin);
[wo, cx] = blobWidth(Io(y0:y1, x0:x1, :), ao(y0:y1, x0:x1) > 0.5, skin);
info.baseWidth = wb; info.mouthWidth = wo;
if ~(wb > 0 && wo > 0), return; end
k = min(max(wb / wo, 0.6), 2);
info.k = k;
if abs(k - 1) <= opts.Tolerance, return; end
cx = cx + x0 - 1;
cy = (min(r) + max(r)) / 2;
T = [k 0 0; 0 sqrt(k) 0; cx * (1 - k), cy * (1 - sqrt(k)), 1];   % 口の中心 (cx, cy) を動かさずに広げる
ref = imref2d([h w]);
for nm = ["mouth_half", "mouth_open"]
    f = fullfile(pd, nm + ".png");
    [I, ~, a] = imread(f); I = im2double(I); a = im2double(a);
    I2 = imwarp(I, affinetform2d(T'), OutputView=ref);
    a2 = min(max(imwarp(a, affinetform2d(T'), OutputView=ref), 0), 1);
    imwrite(im2uint8(I2), f, Alpha=im2uint8(a2));
end
info.changed = true;
end

function [wd, cx] = blobWidth(R, mask, skin)
% 肌の色から離れた所の、いちばん大きい塊の幅と横の中心 (R の中の座標)
d = sqrt(sum((R - reshape(skin, 1, 1, 3)).^2, 3)) .* mask;
M = d > 0.12;
wd = 0; cx = NaN;
if ~any(M, "all"), return; end
M = bwareafilt(M, 1);
cols = find(any(M, 1));
wd = cols(end) - cols(1); cx = (cols(1) + cols(end)) / 2;
end
