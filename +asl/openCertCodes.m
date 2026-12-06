function T = openCertCodes(source, keyFile, opts)
% OPENCERTCODES  修了証のコードを講師の秘密鍵で開いて表にする (学務情報システムの小テストの回答状況の CSV か、コードの並び)
%
%   T = asl.openCertCodes("EnqueteAnswerStatusCsvExport.csv", "dsp2026-ab12_private.json")
%   T = asl.openCertCodes(["ASL1-…", "ASL1-…"], keyFile, Passphrase="合言葉")
%   T の列: row (ファイルの行)・listedSid (回答の在籍番号)・name・submitted (解答日時)・
%           serverScore / serverCorrect (学務情報システムが採点した点数 / 正解数。無ければ NaN)・status (ok / tampered / format / key)・sid (在籍番号)・
%           account (match = 回答の在籍番号がコードの在籍番号と同じ / check)・course・material (資料の印)・correct・total・points・passed・
%           tasksPassed・tasks・tries・minutes・seen / slides (見たスライド / まとめまでの枚数)・time (コードを作った日時)・studentName・
%           certNo (修了証の番号)・notes
%           (sameCodeOthers = 同じコードを別の人も / sameCode / sameSid / version = 資料の版が違う)
%   コードは cert.js (plugins/course) で開く (asl.certRun)。ネットワークには送らない。

arguments
    source
    keyFile (1,1) string
    opts.Passphrase (1,1) string = ""
end
priv = jsondecode(fileread(keyFile, Encoding="UTF-8"));
if ~isfield(priv, "type") || string(priv.type) ~= "asl-cert-private-key"
    error("asl:certKey", "%s", sprintf(asl.tr("修了証の秘密鍵のファイルではありません: %s"), keyFile));
end
isFile = (isstring(source) || ischar(source)) && isscalar(string(source)) && isfile(source);
if isFile && ~endsWith(lower(string(source)), [".xlsx", ".xls"])
    % CSV・テキスト: 文字にしてページの読み方 (tool.js の parseText。見出しの行を探す) に任せる。UTF-8 で読めなければ Shift_JIS
    fid = fopen(source, "r"); b = fread(fid, Inf, "*uint8")'; fclose(fid);
    txt = native2unicode(b, "UTF-8");
    if contains(txt, char(65533)), txt = native2unicode(b, "Shift_JIS"); end
    out = asl.certRun("open", struct(text=string(txt), priv=priv, pass=opts.Passphrase));
    T = toTable(out);
    return
elseif isFile
    C = readcell(source, TextType="string", DatetimeType="text");
    rows = cell(size(C, 1), 1);
    for i = 1:size(C, 1)
        r = C(i, :);
        for j = 1:numel(r)
            v = r{j};
            if ismissing(v), r{j} = ""; elseif isnumeric(v) || islogical(v), r{j} = string(v); else, r{j} = string(v); end
        end
        rows{i} = cellstr([r{:}]);
    end
else
    rows = num2cell(cellstr(string(source(:))));
end
% 行ごとに JSON の配列にする (セルの入れ子を jsonencode に渡すと 1 列に平らになる)
rowsJson = "[" + strjoin(cellfun(@(r) string(jsonencode(r)), rows), ",") + "]";
out = asl.certRun("open", struct(rowsJson=rowsJson, priv=priv, pass=opts.Passphrase));
T = toTable(out);
end

function T = toTable(out)
if isfield(out, "error")
    switch string(out.error)
        case "passphrase", msg = asl.tr("合言葉が違います");
        otherwise,         msg = asl.tr("この秘密鍵では開けません");
    end
    error("asl:certOpen", "%s", msg);
end
if isempty(out.rows), T = table(); return; end
T = struct2table(out.rows, AsArray=true);
for v = string(T.Properties.VariableNames)
    c = T.(v);
    if iscell(c)
        if all(cellfun(@(x) isnumeric(x) && isscalar(x), c)), T.(v) = cell2mat(c);
        else, T.(v) = string(cellfun(@(x) toText(x), c, UniformOutput=false)); end
    end
end
for v = ["correct", "total", "points", "passed", "tasksPassed", "tasks", "minutes", "seen", "slides", "serverScore", "serverCorrect"]
    if ~isnumeric(T.(v)), T.(v) = str2double(string(T.(v))); end     % 開けなかった行は NaN
end
t = string(T.time);
T.time = NaT(height(T), 1, TimeZone="local");
ok = strlength(t) > 0;
T.time(ok) = datetime(t(ok), InputFormat="yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", TimeZone="UTC");
T.time.TimeZone = "local";
end

function s = toText(x)
if isempty(x), s = ""; elseif isnumeric(x), s = string(x); else, s = string(x); end
end
