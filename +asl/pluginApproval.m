function out = pluginApproval(id, action)
% PLUGINAPPROVAL  MATLAB のコードを含む利用者のプラグインの許可 (この PC の設定。コードが変わったら取り消し扱い)
%
%   tf = asl.pluginApproval(id)              % 許可されていて、コードがその後変わっていないか
%   asl.pluginApproval(id, "approve")        % 許可する (アプリの確認で「実行する」を選んだとき)
%   asl.pluginApproval(id, "revoke")         % 取り消す (「プラグイン」のタブ)
%   h = asl.pluginApproval(id, "hash")       % プラグインのフォルダの .m と plugin.json の内容の印
%   setpref("AnimatedSlide", "approvedPlugins") に id → 印 を持つ。印はフォルダの中のすべてのファイルの内容から作る keyHash
%   (.p・.mlx・MEX を足しても変わる。変更を見つけるためで、暗号の強さは無い)。

arguments
    id string
    action string = "status"
end
P = asl.plugins();
p = P([P.id] == id);
if isempty(p) || p.builtin || p.type ~= "matlab"
    out = ~isempty(p) && p.builtin;                 % 組み込みは許可が要らない
    if action == "hash", out = ""; end
    return
end
h = contentHash(p.dir);
appr = getpref("AnimatedSlide", "approvedPlugins", struct());
key = matlab.lang.makeValidName(id);
switch action
    case "hash"
        out = h;
    case "approve"
        appr.(key) = h; setpref("AnimatedSlide", "approvedPlugins", appr); out = true;
    case "revoke"
        if isfield(appr, key), appr = rmfield(appr, key); end
        setpref("AnimatedSlide", "approvedPlugins", appr); out = false;
    otherwise
        out = isfield(appr, key) && string(appr.(key)) == h;
end
end

function h = contentHash(d)
% フォルダの中のすべてのファイル (.m だけでなく .p・.mlx・MEX・画像も) の名前と中身から印を作る
f = dir(fullfile(d, "**", "*"));
f = f(~[f.isdir]);
parts = strings(0, 1);
for i = 1:numel(f)
    p = fullfile(f(i).folder, f(i).name);
    fid = fopen(p, "r"); b = fread(fid, "*uint8")'; fclose(fid);
    parts(end+1) = string(extractAfter(p, strlength(d))) + ":" + keyHash(char(b)) + ":" + numel(b); %#ok<AGROW>
end
parts = sort(parts);
h = string(dec2hex(keyHash(strjoin(parts, char(0))))) + "-" + numel(parts);
end
