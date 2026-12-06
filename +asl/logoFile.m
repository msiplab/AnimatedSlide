function f = logoFile()
% LOGOFILE  MSIP Lab のロゴ (resources/logomsiplab.png)
%
%   f = asl.logoFile()
%
%   窓のアイコン・ヘッダー・発表画面の隅に使う。VoicedSlide と同じ画像。

f = fullfile(asl.appRoot(), "resources", "logomsiplab.png");
end
