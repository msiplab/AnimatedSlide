function [P, cb, ctx, msgs] = pointerOnly(S, imgs, cfg)
% POINTERONLY  音声を合成せずに、セリフの [*語] の位置だけを解決する (発表者が自分の声で話すとき用)
%
%   [P, cb, ctx, msgs] = asl.pointerOnly(S, imgs, cfg)
%
%   P    : スライドごとのセル。各要素は slc.locateMarks の構造体配列 (t, x, y, hold, label, kind, box) で、
%          t はセリフの中での印の順番 (1, 2, …)。x, y, box はページ比率 (0〜1)。
%          pointerMode が "manual" (時刻のポインタ指定ファイル) でも、セリフの印を使う (ライブ発表には時刻が無い)。
%   cb   : 各スライドの画像の中でスライドが占める範囲 [x0 y0 w h] (n×4, 画素)
%   ctx  : slc.pointerContext の結果 (絵コンテの prompt の slc.slideText にも使う)
%   msgs : 見つからない語などの警告
%
%   cfg.pointerMode が "off" なら位置を探さず、P は空の構造体配列、ctx は []。

n = numel(imgs);
ev0 = repmat(struct(t=0, x=NaN, y=NaN, hold=0, label="", kind="", box=nan(1, 4)), 0, 1);
P = repmat({ev0}, n, 1);
msgs = strings(0, 1);
ctx = [];

info = pdfinfo(cfg.pdfFile);                            % Text Analytics Toolbox
ps = info.PageSize(:, 3:4) - info.PageSize(:, 1:2);
cb = zeros(n, 4);
for k = 1:n
    p = ps(min(k, end), :);
    cb(k, :) = slc.contentBox(p(1), p(2), cfg.width, cfg.height);
end
if cfg.pointerMode == "off", return; end

ctx = slc.pointerContext(cfg, imgs);
msgs = [msgs; ctx.msgs];
textVar = slc.langVar(cfg.audioLang);
for k = 1:min(n, height(S))
    [~, marks] = slc.parseMarkers(S.(textVar)(k));
    for i = 1:numel(marks), marks(i).t = i; end     % 時刻の代わりに印の順番 (= 段階)
    [P{k}, m] = slc.locateMarks(ctx, k, marks, cfg);
    msgs = [msgs; m(:)]; %#ok<AGROW>
end
end
