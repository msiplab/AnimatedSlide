function [folder, info] = makeAnimePortrait(photo, opts)
% MAKEANIMEPORTRAIT  顔写真からアニメ風の似顔絵のキャラクターの包みを作る (画像を編集する拡散モデル。NVIDIA の GPU が要る)
%
%   folder = asl.makeAnimePortrait("me.jpg")                                  % <asl.userCharactersDir>/anime/
%   [folder, info] = asl.makeAnimePortrait("me.jpg", Id="muramatsu-anime", Name="村松 (アニメ)", Seed=1)
%   [folder, info] = asl.makeAnimePortrait("", Work=dir)                       % 作った 4 枚 (dir) から包みだけ作り直す
%   [folder, info] = asl.makeAnimePortrait("me.jpg", Seed=3, Steps=50, Glasses="remove", Extra="smiling slightly")
%     Seed (乱数の種。変えると別の絵)・Steps (生成の段数)・Glasses ("photo" 写真のとおり / "remove" 外す)・
%     Extra (指示の文に足す一言。日本語でもよい) は、アプリでは作る前の窓で選ぶ (0.27.0)
%
%   顔写真からアニメ風の似顔絵を作る。ライセンスに問題のないもの、本人の顔に限る。
%   tools/anime_portrait.py (Qwen-Image-Edit-2511、Apache-2.0、diffusers) が PC の中で、写真 → アニメ風の正面の胸像 (base) と、
%   同じ絵で 目を閉じた・口を少し開けた・口を開けた の 3 枚、人の形 (alpha。rembg の isnet-anime、Apache-2.0) を作る。
%   ここでは base と 3 枚の違いから目と口の層を切り出し、asl.makePortrait と同じ形の包み (renderer "layered"、
%   canvas 600×800、足元 (300, 790)、層 body・eyes (open / closed)・mouth (closed / half / open)、kind "portrait"、
%   facing "front"、style "anime") を書く。写真は外に送らず、包みにも入れない。作業のフォルダ (非公開) は終わったら消す。
%   Python は opts.Python (空なら <ユーザーのデータ>/asl/python-portrait の venv)。1 枚目にモデルの読み込みを含めて数分。

arguments
    photo (1, 1) string
    opts.Id (1, 1) string = "anime"
    opts.Name (1, 1) string = ""
    opts.Seed (1, 1) double = 0
    opts.Steps (1, 1) double = 40
    opts.Glasses (1, 1) string {mustBeMember(opts.Glasses, ["photo", "remove"])} = "photo"
    opts.Extra (1, 1) string = ""
    opts.Python (1, 1) string = ""
    opts.Work (1, 1) string = ""                 % 作った 4 枚のあるフォルダ (与えれば生成を飛ばす)
    opts.Keep (1, 1) logical = false             % 作業のフォルダを残す (確かめ用)
    opts.BaseDir (1, 1) string = asl.userCharactersDir()
end
if strlength(opts.Name) == 0, opts.Name = opts.Id; end
work = opts.Work;
if strlength(work) == 0
    if ~isfile(photo), error("asl:portrait", "写真が見つかりません: %s", photo); end
    work = fullfile(asl.privateTmp(), "anime_" + opts.Id);
    if ~isfolder(work), mkdir(work); end
    if ~opts.Keep, c = onCleanup(@() rmdir(work, "s")); end %#ok<NASGU>
    py = opts.Python; if strlength(py) == 0, py = defaultPython(); end
    if ~isfile(py)
        error("asl:animePortraitPython", "アニメ風の似顔絵の Python が見つかりません: %s (マニュアルの「アニメ風の似顔絵」の入れ方)", py);
    end
    tool = fullfile(asl.appRoot(), "tools", "anime_portrait.py");
    cmd = sprintf('"%s" "%s" --photo "%s" --out "%s" --seed %d --steps %d --glasses %s', py, tool, photo, work, opts.Seed, opts.Steps, opts.Glasses);
    if strlength(strtrim(opts.Extra)) > 0                       % 日本語を system の引数に入れると化けるので UTF-8 のファイルで渡す
        ef = fullfile(work, "extra.txt");
        fid = fopen(ef, "w", "n", "UTF-8"); fprintf(fid, "%s", strtrim(opts.Extra)); fclose(fid);
        cmd = [cmd sprintf(' --extra-file "%s"', ef)];
    end
    [st, out] = system(cmd);
    if st ~= 0
        error("asl:animePortrait", "アニメ風の似顔絵を作れませんでした: %s", strtrim(extractAfter(string(out), max(1, strlength(out) - 600))));
    end
end
need = ["base", "eyes_closed", "mouth_half", "mouth_open", "alpha"] + ".png";
for f = need
    if ~isfile(fullfile(work, f)), error("asl:animePortrait", "作った絵がそろっていません: %s", fullfile(work, f)); end
end
base = im2double(imread(fullfile(work, "base.png")));
A = im2double(imread(fullfile(work, "alpha.png"))); A = A(:, :, 1);
V = struct(eyes=im2double(imread(fullfile(work, "eyes_closed.png"))), ...
    half=im2double(imread(fullfile(work, "mouth_half.png"))), open=im2double(imread(fullfile(work, "mouth_open.png"))));

% --- 人の形 (alpha) で切り出し、canvas 600×800 に足元をそろえて置く ---
M = A > 0.5;
M = bwareafilt(M, 1);
[r, cidx] = find(M);
r0 = min(r); r1 = max(r); c0 = min(cidx); c1 = max(cidx);
s = min(780 / (r1 - r0 + 1), 590 / (c1 - c0 + 1));
cw = 600; ch = 800;
crop = @(I) imresize(I(r0:r1, c0:c1, :), s);
B = crop(base); Ai = min(max(crop(A), 0), 1);
[h, w, ~] = size(B); ox = round((cw - w) / 2); oy = 790 - h;

% --- 目と口: 元の絵との違いが大きい所 (顔の中) を層にする ---
[face, low] = faceBox(M(r0:r1, c0:c1), s, h, w);                      % 顔のあたり [x0 y0 x1 y1] (切り出した後)
layer = @(I, part, box) partLayer(B, crop(I), Ai, box, part);
[eyesClosed, eb] = layer(V.eyes, "eyes", face);
% 口は目の下から人の形の 80% まで (頭が大きく写った絵では、口が上から 55% の顔の範囲の外に出た)
mface = [face(1), face(2), face(3), low];
if ~isempty(eb), mface(2) = eb(4); end
[mouthHalf, mb] = layer(V.half, "mouth", mface);
[mouthOpen, mb2] = layer(V.open, "mouth", mface);
info = struct(id=opts.Id, eyesBox=eb, mouthBox=[mb; mb2], face=face, scale=s, work=work);
if isempty(eb), warning("asl:animePortraitEyes", "目を閉じた絵との違いが見つかりませんでした (まばたきは無しになります)。Seed を変えて作り直してください。"); end
if isempty(mb), warning("asl:animePortraitMouth", "口を開けた絵との違いが見つかりませんでした (口は動きません)。Seed を変えて作り直してください。"); end

% --- 包みを書く ---
canvas = @(I, a) toCanvas(I, a, cw, ch, ox, oy);
folder = fullfile(opts.BaseDir, opts.Id);
pd = fullfile(folder, "parts"); if ~isfolder(pd), mkdir(pd); end
[Ib, ab] = canvas(B, Ai); writePart(fullfile(pd, "body.png"), Ib, ab);
z = zeros(ch, cw, 3); za = zeros(ch, cw);
writePart(fullfile(pd, "eyes_open.png"), z, za);
writePart(fullfile(pd, "mouth_closed.png"), z, za);
[I, a] = canvas(eyesClosed(:, :, 1:3), eyesClosed(:, :, 4)); writePart(fullfile(pd, "eyes_closed.png"), I, a);
[I, a] = canvas(mouthHalf(:, :, 1:3), mouthHalf(:, :, 4)); writePart(fullfile(pd, "mouth_half.png"), I, a);
[I, a] = canvas(mouthOpen(:, :, 1:3), mouthOpen(:, :, 4)); writePart(fullfile(pd, "mouth_open.png"), I, a);
info.mouthFit = asl.fitPortraitMouth(folder);                        % 口の層を元の閉じた口の幅に合わせる (0.27.0)

c = asl.characterTemplate(opts.Id, opts.Name);
c.kind = "portrait"; c.style = "anime"; c.facing = "front";          % 正面の絵: 2 人の舞台で左にいても反転しない
c.layers = ["body", "eyes", "mouth"];
c.groups = struct(eyes="body", mouth="body");
headY = oy + round(mean([face(2) face(4)]));
c.pivots = struct(head=[300 headY], body=[300 790]);
c.parts = struct(body="parts/body.png", ...
    eyes=struct(open="parts/eyes_open.png", closed="parts/eyes_closed.png"), ...
    mouth=struct(closed="parts/mouth_closed.png", half="parts/mouth_half.png", open="parts/mouth_open.png"));
c.expressions = struct(neutral=struct(eyes="open", mouth="closed"));
c.idle = struct(blink=struct(every=[2.5 6], dur=0.13), breathe=struct(amp=0.006, period=3.4));
c.ground = 790;
c.personality = "";
c.credit = "Qwen-Image-Edit-2511 (Apache-2.0)";
% 発表画面・録画・始める前の案内に出す一言 (生成 AI で作った似顔絵であることの明示。0.26.0)
c.notice = "似顔絵: 写真から生成 AI (Qwen-Image-Edit-2511) で作成";
c.noticeEn = "Portrait: made from a photo with generative AI (Qwen-Image-Edit-2511)";
fid = fopen(fullfile(folder, "character.json"), "w", "n", "UTF-8");
fprintf(fid, "%s", jsonencode(c, PrettyPrint=true)); fclose(fid);
end

function py = defaultPython()
if ispc
    py = fullfile(string(getenv("LOCALAPPDATA")), "asl", "python-portrait", "Scripts", "python.exe");
else
    py = fullfile(string(getenv("HOME")), ".local", "share", "asl", "python-portrait", "bin", "python");
end
end

function [f, low] = faceBox(M, s, h, w)
% 顔のあたり: 人の形の上から 55% (頭と首) の、横は人の形の中央 70% (肩を除く)。[x0 y0 x1 y1]。low = 上から 80% (口を探す下の端)
M = imresize(M, [h w]) > 0.5;
rows = find(any(M, 2)); top = rows(1);
y1 = top + 0.55 * (rows(end) - top);
band = M(round(top + 0.15 * (y1 - top)):round(y1), :);
cols = find(any(band, 1));
f = [cols(1), top, cols(end), y1];
low = top + 0.8 * (rows(end) - top);
if s <= 0, f = [1 1 w h]; low = h; end
end

function [L, box] = partLayer(B, V, A, face, part)
% 元の絵 B と変えた絵 V の違いの大きい塊 (顔の中。目は大きい順に 2 つ、口は 1 つ) を、形を少し広げて V の色で丸ごと差し替える。
% 位置で上下に分けると、顔の範囲 (人の形の上の方) の切り方しだいで目の真ん中が切れたので、違いの塊の大きさで選ぶ。
% 小さな点 (モデルが作り直すときに背景や服に出る) は面積で捨てる
D = max(abs(V - B), [], 3);
D = imgaussfilt(D, 1.5) .* (A > 0.5);
[h, w] = size(D);
[X, Y] = meshgrid(1:w, 1:h);
inFace = X >= face(1) & X <= face(3) & Y >= face(2) & Y <= face(4);
th = max(0.08, 0.3 * max(D(inFace), [], "all"));
K = imclose(D > th & inFace, strel("disk", 5));
K = bwareaopen(K, round(1e-4 * h * w) + 30);
box = [];
if ~any(K, "all"), L = zeros(h, w, 4); return; end
n = 1; if part == "eyes", n = 2; end
K = bwareafilt(K, min(n, max(bwlabel(K), [], "all")));
st = regionprops(K, "BoundingBox");
bb = cell2mat({st.BoundingBox}');
box = [min(bb(:, 1)), min(bb(:, 2)), max(bb(:, 1) + bb(:, 3)), max(bb(:, 2) + bb(:, 4))];
Mk = imdilate(bwconvhull(K, "objects"), strel("disk", 8));        % 塊の外形を広げ、中は丸ごと差し替える (元の目が透けない)
a = imgaussfilt(double(Mk), 2) .* A;                                 % 縁だけぼかし、人の外には出さない
L = cat(3, V, a);
end

function [I, a] = toCanvas(I0, a0, cw, ch, ox, oy)
I = zeros(ch, cw, 3); a = zeros(ch, cw);
[h, w, ~] = size(I0);
I(oy + (1:h), ox + (1:w), :) = I0;
a(oy + (1:h), ox + (1:w)) = a0;
end

function writePart(file, I, a)
imwrite(im2uint8(I), file, Alpha=im2uint8(a));
end
