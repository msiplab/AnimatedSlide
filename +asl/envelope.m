function env = envelope(y, fs, hz)
% ENVELOPE  口パク用の包絡線 (hz 回/秒の RMS を 0〜1 に正規化)
%
%   env = asl.envelope(y, fs)        % 50 Hz
%   env = asl.envelope(y, fs, hz)
%
%   ページ (web/asl-char.js) は env[floor(audio.currentTime * hz)] で口の開きを決める。
%   小数 2 桁に丸めて JSON を小さくする。

arguments
    y double
    fs double
    hz double = 50
end
if isempty(y), env = zeros(1, 0); return; end
y = mean(double(y), 2);
n = round(fs / hz);
m = ceil(numel(y) / n);
y(end+1:m * n) = 0;
r = sqrt(mean(reshape(y, n, m) .^ 2, 1));
% 少しなめらかに (前後 1 つの平均)、最大で正規化
r = conv(r, [0.25 0.5 0.25], "same");
pk = max(r);
if pk > 0, r = r / pk; end
env = round(r * 100) / 100;
end
