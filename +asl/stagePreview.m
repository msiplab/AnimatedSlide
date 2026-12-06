function [img, L] = stagePreview(cfg, opts)
% STAGEPREVIEW  登場する人のタブの「舞台」: 発表画面の縮図に、メインとサブの姿を今の位置と大きさで置いた絵 (0.25.0)
%
%   [img, L] = asl.stagePreview(cfg)                                % 640×360 の RGB (double) と、役ごとの置き場所
%   [img, L] = asl.stagePreview(cfg, SlideImage="slides/slide01.png", Width=640, Thumbs=T)
%
%   置き方はページ (plugins/cast/page.js の place) と同じ規則: 位置 (right / left / center / outright / outleft / "x,y") と
%   大きさ (画面の高さに対する比率) から足元の位置を決め、左にいる人は右 (内側) を向くよう反転 (正面の絵 facing = "front" は反転しない)。
%   姿の無い役 (声だけ) は描かず、L.(役).box に上の隅 (メインは左、サブは右) の札の場所を返す (アプリが「声だけ」の札を出す)。
%   0.33.0: 前は灰色のシルエットを置いていたが、姿を「出さない」にしても人が残って見え、設定が効いていないように見えた。
%   ページでも声だけの役は姿も位置も使わない。スライドは SlideImage があればその絵、無ければ 4:3 の薄い灰色。
%   L.(役) = struct(box = [x0 y0 x1 y1] (px。ドラッグの当たり判定。声だけなら札)、feet = [fx fy]、label、voiceOnly、present)。
%   L.cb = スライドの範囲 [x0 y0 w h] (px)。L.size = [W H]。
%   メイン・サブのキャラクターと声の割り当てを、画面の上でグラフィカルに行う。

arguments
    cfg struct
    opts.SlideImage (1, 1) string = ""
    opts.Width (1, 1) double = 640
    opts.Thumbs = containers.Map()                 % id → struct(rgb, alpha) (読み込みの使い回し)
end
W = round(opts.Width); H = round(W * 9 / 16);
img = repmat(reshape([0.10 0.10 0.11], 1, 1, 3), H, W);     % 発表画面の黒
% --- スライド ---
slide = [];
if strlength(opts.SlideImage) > 0 && isfile(opts.SlideImage)
    try, slide = im2double(imread(opts.SlideImage)); if size(slide, 3) == 1, slide = repmat(slide, 1, 1, 3); end, catch, slide = []; end
end
if isempty(slide)
    cb = slc.contentBox(4, 3, W, H);
    slide = repmat(reshape([0.93 0.93 0.93], 1, 1, 3), cb(4), cb(3));
    slide(1:3, :, :) = 0.6; slide(end-2:end, :, :) = 0.6; slide(:, 1:3, :) = 0.6; slide(:, end-2:end, :) = 0.6;
else
    cb = slc.contentBox(size(slide, 2), size(slide, 1), W, H);
    slide = imresize(slide, [cb(4) cb(3)]);
end
img = paste(img, slide, ones(size(slide, 1), size(slide, 2)), cb(1) + 1, cb(2) + 1);
B = struct(x=cb(1), y=cb(2), w=cb(3), h=cb(4));
% --- 役 ---
R = asl.roles(cfg);
L = struct(cb=cb, size=[W H]);
for role = ["main", "buddy"]
    r = R.cast.(role);
    if isempty(r)
        L.(role) = struct(present=false, voiceOnly=false, box=[0 0 0 0], feet=[0 0], label="", flip=false);
        continue
    end
    voiceOnly = strlength(r.char) == 0;
    if voiceOnly                                         % 声だけ: 描かない。札の場所 (上の隅)
        bw = round(W * 0.3); bh = round(H * 0.07);
        if role == "main", box = [6 6 6 + bw 6 + bh]; label = "メイン"; else, box = [W - 6 - bw 6 W - 6 6 + bh]; label = "サブ"; end
        L.(role) = struct(present=true, voiceOnly=true, box=box, feet=[0 0], label=label + " (声だけ)", flip=false);
        continue
    end
    cw = 600; ch = 800; feet = [300 790]; facing = "";
    src = r.char; if isfield(r, "src") && strlength(r.src) > 0, src = r.src; end   % id かフォルダ
    if isKey(opts.Thumbs, src)
        t = opts.Thumbs(src); rgb = t.rgb; a = t.alpha; c = t.c;
    else
        [rgb, a, c] = asl.characterThumb(src, 800);
        opts.Thumbs(src) = struct(rgb=rgb, alpha=a, c=c);
    end
    if isfield(c, "canvas") && numel(c.canvas) == 2, cw = c.canvas(1); ch = c.canvas(2); end
    if isfield(c, "feet") && numel(c.feet) == 2, feet = double(c.feet(:))'; end
    if isfield(c, "facing"), facing = string(c.facing); end
    scale = double(r.scale); pos = string(r.pos);
    s = scale * B.h / ch;
    fy = B.y + B.h * 0.995; fx = [];
    if ismember(pos, ["outright", "outleft"])
        if pos == "outright", room = W - (B.x + B.w); else, room = B.x; end
        if room >= 120 * W / 1920
            s = min(s, room / (cw * 0.85));
            if pos == "outright", fx = B.x + B.w + room / 2; else, fx = room / 2; end
            fy = B.y + B.h * 0.97;
        else
            if pos == "outright", pos = "right"; else, pos = "left"; end
        end
    end
    if isempty(fx)
        xy = str2double(split(pos, ","));
        if numel(xy) == 2 && all(~isnan(xy)), fx = B.x + xy(1) * B.w; fy = B.y + xy(2) * B.h;
        elseif pos == "left", fx = B.x + B.w * 0.12;
        elseif pos == "center", fx = B.x + B.w * 0.5;
        else, fx = B.x + B.w * 0.88;
        end
    end
    side = "right"; if fx <= B.x + B.w / 2, side = "left"; end
    flip = side == "left" && facing ~= "front";             % 左の人は右 (内側) を向く。相棒が声だけでも (ページの place と同じ。0.33.0)
    hh = max(2, round(ch * s)); ww = max(2, round(cw * s));
    I = imresize(rgb, [hh ww]); A = min(max(imresize(a, [hh ww]), 0), 1);
    if flip && isfield(c, "noMirror") && ~isempty(c.noMirror)   % 目と口など (noMirror) は反転しない姿を作る
        key = src + "|mirror";
        if ~isKey(opts.Thumbs, key)
            [mr, ma] = asl.characterThumb(src, 800, Mirror=true); opts.Thumbs(key) = struct(rgb=mr, alpha=ma, c=c);
        end
        t = opts.Thumbs(key);
        I = imresize(t.rgb, [hh ww]); A = min(max(imresize(t.alpha, [hh ww]), 0), 1);
        fxl = fx - (cw - feet(1)) * s;
    elseif flip, I = fliplr(I); A = fliplr(A); fxl = fx - (cw - feet(1)) * s; else, fxl = fx - feet(1) * s; end
    x0 = round(fxl); y0 = round(fy - feet(2) * s);
    img = paste(img, I, A, x0 + 1, y0 + 1);
    if role == "main", label = "メイン"; else, label = "サブ"; end
    L.(role) = struct(present=true, voiceOnly=false, box=[x0 y0 x0 + ww y0 + hh], feet=[fx fy], label=label, flip=flip);
end
end

function img = paste(img, I, A, x0, y0)
% I (h×w×3) を透明度 A で img の (x0, y0) (1 始まり) に重ねる。はみ出した分は切る
[H, W, ~] = size(img); [h, w, ~] = size(I);
sx = max(1, 1 - x0 + 1); sy = max(1, 1 - y0 + 1);
ex = min(w, W - x0 + 1); ey = min(h, H - y0 + 1);
if ex < sx || ey < sy, return; end
rows = (y0 + sy - 1):(y0 + ey - 1); cols = (x0 + sx - 1):(x0 + ex - 1);
a = A(sy:ey, sx:ex);
img(rows, cols, :) = I(sy:ey, sx:ex, :) .* a + img(rows, cols, :) .* (1 - a);
end
