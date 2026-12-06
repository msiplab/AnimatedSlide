function r = appRoot()
% APPROOT  AnimatedSlide のフォルダ (web・plugins・characters・resources・latex・tools のある所)
%
%   r = asl.appRoot()
%
%   データのファイルはここから引く。MATLAB では +asl の 1 つ上。単独アプリ (tools/buildApp) では置き場所が違うので
%   slc.deployedRoot で探す (web/viewer.js のあるフォルダ)。

persistent cache
if isempty(cache)
    cache = slc.deployedRoot(fullfile("web", "viewer.js"), string(fileparts(fileparts(mfilename("fullpath")))));
end
r = cache;
end
