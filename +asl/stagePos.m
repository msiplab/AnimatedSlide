function v = stagePos(cb, fx, fy)
% STAGEPOS  舞台 (asl.stagePreview) で姿をドラッグした着地点 (足元 px) → 位置の設定値 (0.25.0)
%
%   v = asl.stagePos(L.cb, fx, fy)     % スライドの外の黒帯なら "outleft" / "outright"、中なら "x,y" (スライドの領域に対する比率、0〜1)

if fx < cb(1), v = "outleft";
elseif fx > cb(1) + cb(3), v = "outright";
else
    u = min(1, max(0, (fx - cb(1)) / cb(3))); w = min(1, max(0, (fy - cb(2)) / cb(4)));
    v = string(sprintf("%.2f,%.2f", u, w));
end
end
