function [folder, c] = writeCharacter(data, baseDir)
% WRITECHARACTER  お絵かきパッドから受け取った部品 (PNG の data URL) をキャラクターの包みとして保存する
%
%   [folder, c] = asl.writeCharacter(data, baseDir)
%
%   data.id, data.name, data.parts: 構造体。フィールド名は "body" / "head" か "eyes/open" のような
%   「層/変種」(asl.DrawTool が JSON から受けるときは "eyes_open" になることがあるので、どちらも受ける)。
%   値は "data:image/png;base64,…"。
%   baseDir/<id>/parts/*.png と character.json (asl.characterTemplate に parts を入れたもの) を書く。

arguments
    data struct
    baseDir string = asl.userCharactersDir()
end
id = regexprep(string(data.id), '[^A-Za-z0-9_\-]', '_');
if strlength(id) == 0, id = "mychar"; end
name = id;
if isfield(data, "name") && strlength(string(data.name)) > 0, name = string(data.name); end
folder = fullfile(baseDir, id);
partsDir = fullfile(folder, "parts");
if ~isfolder(partsDir), mkdir(partsDir); end

c = asl.characterTemplate(id, name);
if isfield(data, "personality") && strlength(string(data.personality)) > 0, c.personality = string(data.personality); end   % パッドの［性格］
c.parts = struct();
layersWithVariants = ["eyes", "mouth", "brows", "armL", "armR", "extra"];
keys = string(fieldnames(data.parts))';
for key = keys
    url = string(data.parts.(key));
    k = replace(key, "_", "/");                        % jsondecode は "/" を使えないので _ で来ることがある
    % "armL_wave" → "armL/wave"、"body" はそのまま。層の名前に _ はないので最初の _ だけを区切りにする
    parts = split(key, "_");
    if numel(parts) >= 2 && ismember(parts(1), layersWithVariants)
        layer = parts(1); variant = strjoin(parts(2:end), "_");
    elseif contains(key, "/")
        kk = split(key, "/"); layer = kk(1); variant = kk(2);
    else
        layer = k; variant = "";
    end
    if strlength(variant) > 0
        file = sprintf("%s_%s.png", layer, variant);
    else
        file = sprintf("%s.png", layer);
    end
    writeDataUrl(url, fullfile(partsDir, file));
    rel = "parts/" + file;
    if strlength(variant) > 0
        if ~isfield(c.parts, layer) || ~isstruct(c.parts.(layer)), c.parts.(layer) = struct(); end
        c.parts.(layer).(variant) = rel;
    else
        c.parts.(layer) = rel;
    end
end
asl.validateCharacter(c, folder);
fid = fopen(fullfile(folder, "character.json"), "w", "n", "UTF-8");
if fid < 0, error("asl:character", "書き込めません: %s", folder); end
cl = onCleanup(@() fclose(fid));
fprintf(fid, "%s", jsonencode(c, PrettyPrint=true));
end

function writeDataUrl(url, file)
m = regexp(url, '^data:image/png;base64,(.*)$', 'tokens', 'once');
if isempty(m), error("asl:character", "PNG の data URL ではありません: %s", file); end
bytes = matlab.net.base64decode(m(1));
fid = fopen(file, "w");
if fid < 0, error("asl:character", "書き込めません: %s", file); end
fwrite(fid, bytes, "uint8");
fclose(fid);
end
