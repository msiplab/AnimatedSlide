function aslAppMain(varargin)
% ASLAPPMAIN  単独アプリ (tools/buildApp) の入口。AnimatedSlideApp を開き、窓がすべて閉じるまで待つ
%
%   AnimatedSlide.exe                  % 空の状態で開く
%   AnimatedSlide.exe slides.pdf       % PDF (.tex / .aslpres も) を開く
%
%   画面の言語を変えるとアプリは窓を作り直す (restartApp) ので、最初の窓だけでなく、窓が 1 つも無くなるまで待つ。

app = AnimatedSlideApp(varargin{:}); %#ok<NASGU>
if ~isdeployed, return; end
while true
    f = findall(groot, "Type", "figure");
    if isempty(f), break; end
    waitfor(f(1));
end
end
