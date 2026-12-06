function aslViewer(file, varargin)
% ASLVIEWER  配布用のコンテンツファイル (.aslpres) を開く専用ビューワー
%
%   aslViewer                              % ファイルを選ぶ
%   aslViewer("talk.aslpres")
%   aslViewer("talk.aslpres", "Fullscreen", "off")
%
%   MATLAB Compiler で単独アプリにする入口 (tools/buildViewerApp.m)。MATLAB の無い PC では MATLAB Runtime で動く。
%   AnimatedSlide のアプリ本体は要らない (.aslpres に発表のページと素材が全部入っている)。
%   相棒 (chat) とマイクはこのビューワーには無い (合成済みの声と吹き出しは出る)。

if nargin < 1 || strlength(string(file)) == 0
    [f, p] = uigetfile({"*.aslpres", "AnimatedSlide の発表 (*.aslpres)"}, "開く発表");
    if isequal(f, 0), return; end
    file = fullfile(p, f);
end
fs = true;
for i = 1:2:numel(varargin) - 1
    if strcmpi(string(varargin{i}), "Fullscreen")
        v = string(varargin{i + 1});
        fs = ~any(strcmpi(v, ["off", "false", "0", "no"]));
    end
end
if ~isdeployed
    here = fileparts(mfilename("fullpath"));
    if isfile(fullfile(here, "aslSetup.m")), run(fullfile(here, "aslSetup.m")); end
end
P = asl.openPackage(string(file), Fullscreen=fs);
if isdeployed && ~isempty(P.Fig) && isvalid(P.Fig)
    waitfor(P.Fig);                                   % 窓が閉じるまでプロセスを保つ
end
end
