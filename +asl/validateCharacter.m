function msgs = validateCharacter(c, folder)
% VALIDATECHARACTER  キャラクターの包みを確かめる (部品のファイルがあるか、表情が部品を指しているか)
%
%   msgs = asl.validateCharacter(c, folder)    % 問題は msgs (string 配列) に。致命的なら asl:character のエラー
%
%   必須: id、canvas [幅 高さ]、parts.body か parts.head のどちらか。
%   表情が指す変種 (eyes.closed など) がなければ注意だけ (描画は基本の変種で代用する)。

msgs = strings(0, 1);
if ~isfield(c, "id") || strlength(string(c.id)) == 0, error("asl:character", "character.json に id がありません"); end
if ~isfield(c, "canvas") || numel(c.canvas) ~= 2, error("asl:character", "character.json の canvas は [幅 高さ] です"); end
if ~isfield(c, "parts") || ~isstruct(c.parts), error("asl:character", "character.json に parts がありません"); end
if ~isfield(c.parts, "body") && ~isfield(c.parts, "head")
    error("asl:character", "parts に body か head が要ります");
end
for layer = string(fieldnames(c.parts))'
    p = c.parts.(layer);
    if ischar(p) || isstring(p)
        checkFile(string(p), layer);
    elseif isstruct(p)
        for v = string(fieldnames(p))'
            if strlength(string(p.(v))) > 0, checkFile(string(p.(v)), layer + "." + v); end
        end
    end
end
if isfield(c, "expressions")
    for ex = string(fieldnames(c.expressions))'
        e = c.expressions.(ex);
        for layer = string(fieldnames(e))'
            v = string(e.(layer));
            if v == "none", continue; end
            if ~isfield(c.parts, layer) || ~isstruct(c.parts.(layer)) || ~isfield(c.parts.(layer), v)
                msgs(end+1) = sprintf("表情 %s の %s.%s の部品がありません (基本の部品で代用します)", ex, layer, v); %#ok<AGROW>
            end
        end
    end
end

    function checkFile(rel, what)
        if startsWith(rel, "data:"), return; end
        if ~isfile(fullfile(folder, rel))
            error("asl:character", "部品のファイルがありません: %s (%s)", rel, what);
        end
    end
end
