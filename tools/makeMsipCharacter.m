function makeMsipCharacter(outDir)
% MAKEMSIPCHARACTER  キャラクター「ミッピー」の部品 PNG と character.json を作る
%
%   makeMsipCharacter                        % characters/msip に書く
%   makeMsipCharacter("/tmp/chars")
%
%   MSIP Lab のロゴ (研究室の持ち物) のマーク = 3 枚の平行四辺形 (青・緑・橙。立方体の 3 面を
%   ばらして置いたもの) をそのまま「からだ」にし、その上に丸い顔を乗せた姿。
%   顔は M・S・I・P でできている (まゆ = M、目 = 横にした S、鼻 = I、口 = 横にした P でベロを出す)。
%   図形は poly2mask で 2 倍の解像度に描いてから縮小する (縁のなめらかな透過 PNG)。
%   ロゴの画像そのものは貼らない (自前に描いた図形だけ)。出所は CREDITS.md を参照。
%
%   層: mark (マーク。f00〜f15 のコマ送り) / body (足としっぽ) / head / brows (M) / eyes (S) / nose (I) / mouth (P) / armL (杖つき。キャラクターの右手) / armR / extra

arguments
    outDir string = fullfile(fileparts(fileparts(mfilename("fullpath"))), "characters", "msip")
end
W = 600; H = 800;

% ロゴから採った色 (16 進のリテラルは uint8 なので double にしてから割る)
blue   = double([0x20 0x70 0xB0]) / 255;
orange = double([0xC0 0x50 0x10]) / 255;
green  = double([0x50 0x80 0x30]) / 255;
ink    = [0.13 0.15 0.17];      % 輪郭・目・腕の濃い色
face   = [0.97 0.975 0.97];     % 顔の下地
white  = [1 1 1];
sky    = [0.55 0.80 1.00];

% ロゴのマーク (3 枚の面) を「からだ」にし、その上に丸い顔を乗せる。
% マークは mark グループ (軸 = マークの中心) なので、顔や手はそのままにマークだけ回せる。
markCtr = [300 500];            % マークの中心 (= mark グループの軸)
rFace = 118;                    % 顔の半径 (大きめの頭でずんぐりむっくりに)
hub   = [300, 422 - rFace - 11]; % 顔の中心 (首なし。顔の下の縁 (輪郭込み) がマークの上の縁 (y≈422) に触れる位置)
shL = [228 452]; shR = [372 452];   % 肩

parts = struct();

%% --- ロゴのマーク (3 枚の面。立方体が回るアニメーション) ---
% 動きは研究室のアニメーション (msiplabanime300x300.gif、16 コマ。立方体が回って、閉じた箱 ↔ ロゴの配置を
% 行き来する) をそのまま使う: 各コマの 3 面の多角形 (tools/msipMarkFrames.m) を mark_f00〜f15 に描き、
% ビューワーがコマ送りする (character.json の markAnim)。数式で近似しない (何度か試して合わなかった)。
F = msipMarkFrames();
gifCtr = [151 127];                          % GIF の中のマークの中心 (全コマの外接矩形の中心)
kg = 1.35;                                   % GIF (300 px) → キャラクターのキャンバス
atg = @(xy) markCtr + kg * (xy - gifCtr);
for f = 1:numel(F)
    P = canvas(W, H);
    P = fill(P, atg(F(f).G), green);         % 奥から: 緑 → 橙 → 青 (青がいちばん手前)
    P = fill(P, atg(F(f).O), orange);
    P = fill(P, atg(F(f).B), blue);
    parts.mark.(sprintf("f%02d", f - 1)) = P;
end
markDelays = [F.delay];

%% --- 胴体 (足だけ。からだはマークそのもので、頭はその上に直接乗る) ---
% 首はなし (頭をマークの上に直接乗せる)。足はマークの下にもぐらせて (層の順: body → mark)、
% マークの下の縁 (コマによって y≈570〜640) から短く出す。
P = canvas(W, H);
P = fill(P, roundedRect(238, 560, 294, 650, 26), ink);            % 足 (太く短く。見える長さ 15〜85 px)
P = fill(P, roundedRect(306, 560, 362, 650, 26), ink);
% しっぽ: 杖 (キャラクターの右手 = 見て左) と逆の、見て右側に、マークの下から曲線で出て、先がハート。
% 根もとはマークの下に隠れる
tailPts = bezier([384 612; 446 664; 514 628; 514 548], 40);         % 短め (以前の半分ほど) で先を斜め上に (右下のロゴにかぶらない)
P = polyline(P, tailPts, 11, ink);
P = fill(P, heart(522, 514, 26, 22), ink);                      % ハートの大きさは元のまま。先のハート (少し外に傾ける。しっぽの端が下の尖りにつながる)
parts.body = P;

%% --- 顔 (M・S・I・P でできている: まゆ = M、目 = 横にした S、鼻 = I、口 = 横にした P でベロ出し) ---
hy = hub(2);
P = canvas(W, H);
% 小さな角 (悪魔の絵文字 😈 風)。頭の上の左右に、先が少し内側に曲がる短い角
for s = [-1 1]
    bx = hub(1) + s * 70; by = hy - 96;                               % 角の根もと (頭の輪郭の上)
    P = fill(P, polygon([bx - s * 20, by + 8; bx + s * 14, by + 10; bx + s * 20, by - 16; ...
                         bx + s * 4, by - 46; bx - s * 4, by - 18]), ink);
end
P = fill(P, ellipse(hub(1), hy, rFace + 11, rFace + 11), ink);
P = fill(P, ellipse(hub(1), hy, rFace, rFace), face);
parts.head = P;

% まゆ = M (両まゆがつながった M。真ん中の谷が眉間)
M = @(dy, dl, dr) [232 hy-46+dy+dl; 250 hy-78+dy+dl; 300 hy-50+dy; 350 hy-78+dy+dr; 368 hy-46+dy+dr];
parts.brows.neutral = polyline(canvas(W, H), M(0, 0, 0), 8, ink);
parts.brows.up      = polyline(canvas(W, H), M(-10, 0, 0), 8, ink);
parts.brows.down    = polyline(canvas(W, H), M(6, 10, 10), 8, ink);         % 外側を下げて怒り気味
parts.brows.sly     = polyline(canvas(W, H), M(0, 8, -8), 8, ink);          % 片方だけ上げる (いたずらっ子)
parts.brows.keen    = polyline(canvas(W, H), [232 hy-62; 250 hy-80; 300 hy-40; 350 hy-80; 368 hy-62], 9, ink);   % きりっ (内側を下げた鋭い M)

% 目 = 横にした S を 1 つ。左の輪が左目、右の輪が右目。
% 半円 2 つ (∿) では波線に見えて S と分からなかったので、S の字のとおり 215° の弧 2 つ (端が巻き込む) で描く。
% 輪の中にひとみの点を打つ。dx はひとみの向き (よそ見)
% 横に 1.6 倍に伸ばして横長の目にする
sEye = @(P, cx, cy, dx) fill(fill(fill(fill(P, sShape(cx, cy, 19, 7, 1, 1.6), ink), sShape(cx, cy, 19, 7, 2, 1.6), ink), ...
    ellipse(cx - 27 + dx, cy - 9, 7, 5), ink), ellipse(cx + 27 + dx, cy + 9, 7, 5), ink);
parts.eyes.open = sEye(canvas(W, H), 300, hy - 14, 0);
P = canvas(W, H); P = fill(P, thickLine(240, hy - 14, 360, hy - 14, 7), ink);                    % とじる (一本線)
parts.eyes.closed = P;
P = canvas(W, H); for x = [258 342], P = fill(P, arcLine(x, hy - 6, 21, 200, 340, 8), ink); end   % にっこり (^ ^)
parts.eyes.happy = P;
parts.eyes.side = sEye(canvas(W, H), 308, hy - 10, 5);                                           % よそ見 (恥ずかしがり)
% きらきらの目 (専門用語を言うときの「きりっ」「きらきら」): S の目に 4 つ角の星のハイライト
P = sEye(canvas(W, H), 300, hy - 14, 0);
% ひとみの上に大きな星 (縁取りつきで目立つように) と小さな星
for e = [273 hy-23; 327 hy-5]'
    P = fill(P, star(e(1), e(2), 19, 7), ink);
    P = fill(P, star(e(1), e(2), 15, 5), white);
    P = fill(P, star(e(1) + 14, e(2) - 12, 9, 3.5), ink);
    P = fill(P, star(e(1) + 14, e(2) - 12, 6.5, 2.4), white);
end
parts.eyes.sparkle = P;

% 鼻 = I (セリフつき)
P = canvas(W, H);
P = fill(P, thickLine(300, hy + 22, 300, hy + 44, 7), ink);
P = fill(P, thickLine(291, hy + 22, 309, hy + 22, 6), ink);
P = fill(P, thickLine(291, hy + 44, 309, hy + 44, 6), ink);
parts.nose = P;

% 口 = 横にした P (横棒が口、下に垂れた丸がベロ)
tongue = [0.95 0.50 0.56];
pMouth = @(P) fill(fill(fill(P, halfDisc(312, hy + 62, 13), tongue), arcLine(312, hy + 62, 13, 0, 180, 5), ink), ...
                   thickLine(278, hy + 62, 324, hy + 62, 7), ink);
parts.mouth.closed = pMouth(canvas(W, H));
P = canvas(W, H); P = fill(P, ellipse(300, hy + 64, 18, 10), ink);
parts.mouth.half = P;
P = canvas(W, H);
P = fill(P, ellipse(300, hy + 66, 23, 20), ink);
P = fill(P, ellipse(300, hy + 76, 12, 8), tongue);
parts.mouth.open = P;
P = canvas(W, H); P = fill(P, arcLine(300, hy + 46, 30, 20, 160, 8), ink);
parts.mouth.smile = P;
P = canvas(W, H); P = fill(P, arcLine(306, hy + 46, 30, 15, 150, 8), ink); P = fill(P, ellipse(334, hy + 56, 5, 5), ink);
parts.mouth.grin = P;

%% --- うで (肩から。からだの手前に出る。短めにして可愛く) ---
% キャラクターの右手 (こちらから見て左の armL) には杖。杖は指し棒を兼ね、
% 先は人差し指を立てた小さな手。下ろした手では少し外に傾けて縦に持ち、
% 手を上げる (wave) と杖も上がり、指さす (point) では杖が左上 45° を向く (character.json の pointDir = -135。
% asl-char.js の aim が armL をまわして杖の先の指をポインタに向ける)。手は杖の上に重ねる
staff = @(P, x0, y0, x1, y1) pointerHand(fill(P, thickLine(x0, y0, x1, y1, 10), ink), x1, y1, atan2d(y1 - y0, x1 - x0), ink, face);
P = staff(canvas(W, H), 204, 600, 158, 332);
P = fill(fill(P, thickLine(shL(1), shL(2), 196, 512, 40), ink), ellipse(196, 518, 30, 28), ink);
parts.armL.down = P;
P = staff(canvas(W, H), 196, 470, 170, 230);
P = fill(fill(P, thickLine(shL(1), shL(2), 184, 386, 40), ink), ellipse(182, 378, 32, 30), ink);
parts.armL.wave = P;
P = staff(canvas(W, H), 200, 424, 96, 320);                              % 杖を左上 45° に (pointDir)
P = fill(fill(P, thickLine(shL(1), shL(2), 172, 396, 40), ink), ellipse(170, 394, 32, 30), ink);
parts.armL.point = P;
% 左手 (見て右の armR) は下ろした手だけ (指し棒は杖が兼ねるので point は無い)
parts.armR.down = fill(fill(canvas(W, H), thickLine(shR(1), shR(2), 404, 512, 40), ink), ellipse(404, 518, 30, 28), ink);

% 顔の部品 (まゆ・目・鼻・口) を顔の中心を軸に少し大きく
fs = 1.15;
for layer = ["brows", "eyes", "nose", "mouth"]
    if ~isfield(parts.(layer), "rgb")                 % 変種の構造体 (1 枚の部品も struct なので rgb の有無で見分ける)
        for v = string(fieldnames(parts.(layer)))', parts.(layer).(v) = zoomAt(parts.(layer).(v), hub(1), hy, fs); end
    else
        parts.(layer) = zoomAt(parts.(layer), hub(1), hy, fs);
    end
end

%% --- おまけ ---
P = canvas(W, H);
P = fill(P, polygon([432 hy-148; 456 hy-94; 432 hy-76; 408 hy-94]), sky);
P = fill(P, ellipse(432, hy - 92, 25, 19), sky);
parts.extra.sweat = P;
P = canvas(W, H);
for i = 1:3, P = fill(P, ellipse(424 + 25 * i, hy - 124 - 14 * i, 9 + 2 * i, 9 + 2 * i), ink); end
parts.extra.note = P;
P = canvas(W, H);                                                  % ほお染め (恥ずかしがり)
for x = [232 368], P = fill(P, ellipse(x, hy + 36, 24, 12), [0.98 0.62 0.66]); end
parts.extra.blush = P;

writeParts(outDir, "msip", "ミッピー", parts, W, H, shL, shR, markDelays);
fprintf("書きました: %s\n", outDir);
end

%% ===== character.json =====
function writeParts(dir, id, name, parts, W, H, shL, shR, markDelays)
partsDir = fullfile(dir, "parts");
if ~isfolder(partsDir), mkdir(partsDir); end
c = asl.characterTemplate(id, name);
c.nameEn = "Mippy";                                        % 英語の画面での名前 (asl.listCharacters)
c.nicknames = ["ミッピー", "エムシップ", "msip", "Mippy"];  % 相棒が呼ばれたと見なす名前 (音声認識の表記ゆれ対策。英語は Mippy)
c.personality = "いたずらっ子だけど憎めない。無邪気で純粋。自信たっぷりに見えるけど少しおっちょこちょいで、本当は恥ずかしがり屋。" + ...
    "明るく短く話し、たまに得意げに言い切るが、間違えると照れて笑ってごまかす。相手をからかっても、最後は必ず励ます。";
c.layers = ["body", "mark", "armL", "head", "brows", "eyes", "nose", "mouth", "armR", "extra"];   % 足はマークの下
c.groups = struct(mark="mark");
c.noMirror = ["eyes", "mouth"];   % 左右を反転して立つときも、目 (S) と口 (P) は文字の形なので元の向きのまま
c.pivots.mark = [300 500];
c.pivots.armL = shL;
c.pivots.armR = shR;
c.pivots.head = [300 410];     % 顔の下の縁 (うなずきの軸)
% 指さしは杖 (右手 = armL) で。杖の先 (人差し指) は左上 45° を向いて描いてある
c.pointDir = -135;
% 地面 (影を落とす高さ)。足 (y 560〜650) とマークの下の端 (最大 660) が絵の一番下で、feet (790) はそれより 130 下にある。
% 影を feet に描くと足から離れて見えたので、部品の一番下の不透明な画素 (660) を地面にする
c.ground = 660;
c.actions.point = struct(dur=0.4, set=struct(armL="point"), aim="armL", hold=true, ...
    kf={{struct(t=0, armL=struct(rot=0)), struct(t=1, armL=struct(rot=0))}});
% マークのコマ送り (研究室のアニメーションの 16 コマ。0 と 10 のコマで 1 秒止まる)
c.markAnim = struct(layer="mark", frames=numel(markDelays), delays=markDelays, speed=1);
% act=spin: 1 周を 1.6 秒で速回し (見せ場)
c.actions.spin = struct(dur=1.6, markCycle=1);
% 性格に合う表情を足す
c.expressions.mischievous = struct(eyes="open",  mouth="grin",   brows="sly",     extra="none");   % いたずらっ子
c.expressions.shy         = struct(eyes="side",  mouth="closed", brows="up",      extra="blush");  % 恥ずかしがり
c.expressions.proud       = struct(eyes="closed", mouth="grin",  brows="up",      extra="none");   % 得意げ
c.expressions.oops        = struct(eyes="open",  mouth="half",   brows="down",    extra="sweat");  % おっちょこちょい
c.expressions.keen        = struct(eyes="sparkle", mouth="grin", brows="keen",    extra="none");   % きりっ・きらきら (専門用語を言うとき)
c.expressions.happy.mouth = "smile";
c.parts = struct();
for layer = string(fieldnames(parts))'
    p = parts.(layer);
    if isfield(p, "rgb")
        f = layer + ".png"; writePng(p, fullfile(partsDir, f), W, H); c.parts.(layer) = "parts/" + f;
    else
        for v = string(fieldnames(p))'
            f = layer + "_" + v + ".png"; writePng(p.(v), fullfile(partsDir, f), W, H);
            c.parts.(layer).(v) = "parts/" + f;
        end
    end
end
fid = fopen(fullfile(dir, "character.json"), "w", "n", "UTF-8");
fprintf(fid, "%s", jsonencode(c, PrettyPrint=true)); fclose(fid);
end

function writePng(P, file, W, H)
rgb = imresize(P.rgb, [H W], "bilinear");
a = max(0, min(1, imresize(P.a, [H W], "bilinear")));
for ch = 1:3                                           % 縁の黒いにじみを防ぐ (アルファで割り戻す)
    layer = rgb(:, :, ch);
    layer(a > 0) = min(1, layer(a > 0) ./ max(a(a > 0), 0.05));
    rgb(:, :, ch) = layer;
end
imwrite(im2uint8(rgb), file, Alpha=a);
end

function P = zoomAt(P, cx, cy, s)
% 描いた部品を (cx, cy) を中心に s 倍に拡大する (線の太さも一緒に太る)
T = affinetform2d([s 0 (1 - s) * 2 * cx; 0 s (1 - s) * 2 * cy; 0 0 1]);
R = imref2d(size(P.a));
P.rgb = imwarp(P.rgb, T, "linear", OutputView=R);
P.a = imwarp(P.a, T, "linear", OutputView=R);
end

%% ===== 図形 (2 倍の解像度のマスクに描く) =====
function P = canvas(W, H)
P = struct(rgb=zeros(2 * H, 2 * W, 3), a=zeros(2 * H, 2 * W), W=W, H=H);
end

function P = fill(P, xy, color)
m = poly2mask(2 * xy(:, 1), 2 * xy(:, 2), 2 * P.H, 2 * P.W);
for ch = 1:3
    layer = P.rgb(:, :, ch); layer(m) = color(ch); P.rgb(:, :, ch) = layer;
end
P.a(m) = 1;
end

function P = polyline(P, pts, w, color)
% 折れ線 (端の丸い太い線をつなぐ)
for i = 1:size(pts, 1) - 1
    P = fill(P, thickLine(pts(i, 1), pts(i, 2), pts(i + 1, 1), pts(i + 1, 2), w), color);
end
end

function xy = halfDisc(cx, cy, r)
% 下半分の半円板 (ベロ)
t = linspace(0, pi, 32)';
xy = [cx + r * cos(t), cy + r * sin(t)];
end

function xy = para(v0, u, v)
% 基点 v0 から 2 つの辺ベクトル u, v が張る平行四辺形 (ロゴのマークの 1 面)
xy = [v0; v0 + u; v0 + u + v; v0 + v];
end

function xy = ellipse(cx, cy, rx, ry)
t = linspace(0, 2 * pi, 96)';
xy = [cx + rx * cos(t), cy + ry * sin(t)];
end

function xy = ring(cx, cy, r, w)
t = linspace(0, 2 * pi, 96)';
xy = [cx + (r + w / 2) * cos(t), cy + (r + w / 2) * sin(t); ...
      cx + (r - w / 2) * cos(flipud(t)), cy + (r - w / 2) * sin(flipud(t))];
end

function xy = polygon(xy)
end

function xy = roundedRect(x0, y0, x1, y1, r)
pts = [x0 y0; x1 y0; x1 y1; x0 y1];
xy = zeros(0, 2);
for i = 1:4
    p0 = pts(mod(i - 2, 4) + 1, :); p1 = pts(i, :); p2 = pts(mod(i, 4) + 1, :);
    v1 = (p0 - p1) / norm(p0 - p1); v2 = (p2 - p1) / norm(p2 - p1);
    q1 = p1 + v1 * r;
    ctr = p1 + (v1 + v2) / norm(v1 + v2) * r / cos(acos(dot(v1, v2)) / 2);
    a1 = atan2(q1(2) - ctr(2), q1(1) - ctr(1));
    q2 = p1 + v2 * r;
    a2 = atan2(q2(2) - ctr(2), q2(1) - ctr(1));
    if a2 - a1 > pi, a2 = a2 - 2 * pi; elseif a1 - a2 > pi, a2 = a2 + 2 * pi; end
    t = linspace(a1, a2, 12)';
    rr = norm(q1 - ctr);
    xy = [xy; ctr(1) + rr * cos(t), ctr(2) + rr * sin(t)]; %#ok<AGROW>
end
end

function xy = thickLine(x0, y0, x1, y1, w)
d = [x1 - x0, y1 - y0]; L = norm(d); if L == 0, d = [1 0]; else, d = d / L; end
ang = atan2(d(2), d(1));
t1 = linspace(ang + pi / 2, ang + 3 * pi / 2, 16)';
t2 = linspace(ang - pi / 2, ang + pi / 2, 16)';
xy = [x0 + (w / 2) * cos(t1), y0 + (w / 2) * sin(t1); x1 + (w / 2) * cos(t2), y1 + (w / 2) * sin(t2)];
end

function xy = sShape(cx, cy, r, w, half, sx)
% 横にした S の字の片方の輪 (half = 1: 左、2: 右)。上下の輪が 240° ずつの弧で、端が内側に巻き込む (S に見える)。
% 立てた S (画像座標、y は下向き) を作ってから 90° 回す。字の S らしく見せるため、2 つの輪の中心を
% 斜めにずらし (上の輪は右寄り、下の輪は左寄り)、つなぎ目の背骨が斜め (phi) になるようにする
% (中心を縦にそろえると背骨が水平になり、波線 ∿ か G に見えて S と分からなかった)。
phi = 28 * pi / 180;                           % 背骨の傾き
d = r * sin(phi); h = r * cos(phi);
span = 225;                                    % 輪の弧の長さ (°)。端が少し巻き込む
if half == 1
    c0 = [d -h];  a0 = 90 + 28;                % 上の輪: つなぎ目 (左下) → 左 → 上 → 右上の端
else
    c0 = [-d h];  a0 = 270 + 28;               % 下の輪: つなぎ目 (右上) → 右 → 下 → 左下の端
end
t = linspace(a0, a0 + span, 48)' * pi / 180;
outer = c0 + (r + w / 2) * [cos(t), sin(t)];
inner = c0 + (r - w / 2) * [cos(flipud(t)), sin(flipud(t))];
xy = [outer; inner];
xy = [xy(:, 2) * sx, -xy(:, 1)];               % 90° 回す (S を横に倒す。上の輪が左に来る) + 横に sx 倍
xy = xy + [cx cy];
end

function pts = bezier(C, n)
% 3 次ベジェ曲線 (制御点 C: 4×2) を n 点に
t = linspace(0, 1, n)';
pts = (1 - t).^3 .* C(1, :) + 3 * (1 - t).^2 .* t .* C(2, :) + 3 * (1 - t) .* t.^2 .* C(3, :) + t.^3 .* C(4, :);
end

function P = pointerHand(P, cx, cy, dirDeg, ink, skin)
% 杖の先の「人差し指を立てた小さな手」。(cx, cy) に、指が dirDeg (0 = 右、-90 = 上) を向くように描く
R = @(xy) xy * [cosd(dirDeg) sind(dirDeg); -sind(dirDeg) cosd(dirDeg)] + [cx cy];   % 局所座標 (指は +x 向き) を回す
fist = @(r) R(ellipse(10, 0, r, r * 0.85));
P = fill(P, fist(24), ink);                                   % こぶし (縁取り)
P = fill(P, R(thickLine(24, -2, 64, -2, 18)), ink);          % 人差し指 (縁取り)
P = fill(P, R(thickLine(8, -16, 20, -30, 13)), ink);         % 親指 (縁取り)
P = fill(P, fist(19), skin);
P = fill(P, R(thickLine(24, -2, 62, -2, 12)), skin);
P = fill(P, R(thickLine(8, -16, 19, -28, 8)), skin);
P = fill(P, R(thickLine(14, 8, 20, 10, 3)), ink);            % 握った指の線
P = fill(P, R(thickLine(13, 14, 19, 16, 3)), ink);
end

function xy = star(cx, cy, rOut, rIn)
% 4 つ角の星 (きらきら)。外側の半径 rOut、内側 rIn
t = (0:7)' * pi / 4 - pi / 2;
r = repmat([rOut; rIn], 4, 1);
xy = [cx + r .* cos(t), cy + r .* sin(t)];
end

function xy = heart(cx, cy, s, rotDeg)
% ハート (中心 (cx, cy)、大きさ s、rotDeg 度回す。先が下)
t = linspace(0, 2 * pi, 64)';
x = 16 * sin(t).^3;
y = -(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t));
xy = [x y] * (s / 16);
a = rotDeg * pi / 180; R = [cos(a) -sin(a); sin(a) cos(a)];
xy = xy * R' + [cx cy];
end

function xy = arcLine(cx, cy, r, deg0, deg1, w)
t = linspace(deg0, deg1, 32)' * pi / 180;
outer = [cx + (r + w / 2) * cos(t), cy + (r + w / 2) * sin(t)];
inner = [cx + (r - w / 2) * cos(flipud(t)), cy + (r - w / 2) * sin(flipud(t))];
xy = [outer; inner];
end
