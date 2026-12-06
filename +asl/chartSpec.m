function [c, msgs] = chartSpec(args, k, cfg)
% CHARTSPEC  台本の @chart の引数から、ビューワーが描くグラフの仕様 (データ入り) を作る
%
%   [c, msgs] = asl.chartSpec(args, k, cfg)
%
%   args : asl.parseDirective の args (id, kind, data | fn, x, y, build, from, show, at, title, xlabel, ylabel, ymin, ymax)
%     kind  : "line" (既定) / "bar" / "scatter"
%     data  : CSV (1 行目が列名。台本・PDF・出力先のフォルダから相対で探す)。x= の列が横軸、y= の列 (コンマ区切り) が系列
%     fn    : MATLAB の関数名。T = fn(cfg, k) で table (x= y= の列) か struct(x, series(:).name/y) を返す
%     build : "series" (既定。系列を 1 つずつ段階で出す) / "points" (点を 1 つずつ) / "none" (最初から全部)
%     from  : 最初の系列 (点) を出す段階 (既定 1)。show : グラフの枠を出す段階 (既定 0 = スライドを出したとき)
%     at    : "x,y,w,h" (スライドの領域に対する比率。既定 0.55,0.15,0.40,0.60)
%     param / values / value / plabel : パラメータを変えたグラフ (例 param=sigma values=10,20,30)。値ごとにデータを作り、
%             ページで ◀ ▶・スライダー・[ ] キーで切り替える (ブラウザ版でも動く。軸の範囲は全部の値で共通)。
%             fn= なら T = fn(cfg, k, p) (p.<param> = 値。数に読めれば数)、data= なら CSV の <param> 列の値で行を分ける。
%             value= は最初に出す値 (既定 values の最初)、plabel= は画面に出す名前 (既定 param)
%   c : struct(id, kind, title, xlabel, ylabel, x, series{...}, at, build, from, show, nBuild
%             [, param, paramLabel, variants{value, x, series}, variant]) か [] (読めないとき)
%   msgs : 注意 (ファイルが無いなど)

arguments
    args struct
    k double
    cfg struct
end
c = []; msgs = strings(0, 1);
get = @(name, default) getField(args, name, default);
id = get("id", sprintf("chart%d", k));
kind = lower(get("kind", "line"));
if ~ismember(kind, ["line", "bar", "scatter"]), msgs(end+1) = sprintf("スライド %d の @chart %s: kind=%s は line / bar / scatter のどれかにしてください (line にします)", k, id, kind); kind = "line"; end

% --- データ ---
% param= values= (パラメータを変えたグラフ): 値ごとにデータを作り、ページで切り替える (ブラウザ版でも動く)
pname = get("param", "");
pvals = strings(1, 0);
if strlength(pname) > 0
    pvals = strtrim(split(get("values", ""), ","))';
    pvals = pvals(strlength(pvals) > 0);
    if isempty(pvals)
        msgs(end+1) = sprintf("スライド %d の @chart %s: param=%s には values= (コンマ区切り) が要ります (パラメータは使いません)", k, id, pname);
        pname = "";
    end
end
x = []; series = {}; variants = {};
try
    if strlength(get("data", "")) > 0 && strlength(get("fn", "")) == 0
        file = findFile(get("data", ""), cfg);
        if strlength(file) == 0
            msgs(end+1) = sprintf("スライド %d の @chart %s: データ %s が見つかりません (グラフは出しません)", k, id, get("data", ""));
            return
        end
        T = readtable(file, VariableNamingRule="preserve", TextType="string");
    elseif strlength(get("fn", "")) == 0
        msgs(end+1) = sprintf("スライド %d の @chart %s: data= か fn= が要ります (グラフは出しません)", k, id);
        return
    end
    if strlength(pname) == 0
        if strlength(get("fn", "")) > 0, [x, series] = fromFn(get("fn", ""), cfg, k, [], get("x", ""), get("y", ""));
        else, [x, series] = fromTable(T, get("x", ""), get("y", "")); end
    else
        for v = pvals
            if strlength(get("fn", "")) > 0
                p = struct(); p.(pname) = paramValue(v);            % param= は関数の引数の名前 (英数字)
                [xv, sv] = fromFn(get("fn", ""), cfg, k, p, get("x", ""), get("y", ""));
            else
                if ~ismember(pname, string(T.Properties.VariableNames)), error("CSV に param の列 %s がありません。", pname); end
                col = T.(pname);
                if isnumeric(col), rows = abs(col - paramValue(v)) < 1e-9 * max(1, abs(paramValue(v))); else, rows = string(col) == v; end
                if ~any(rows), error("CSV の列 %s に値 %s の行がありません。", pname, v); end
                T2 = T(rows, :); T2.(pname) = [];
                [xv, sv] = fromTable(T2, get("x", ""), get("y", ""));
            end
            variants{end+1} = struct(value=v, x=xv, series={sv}); %#ok<AGROW>
        end
        v0 = find(pvals == get("value", pvals(1)), 1); if isempty(v0), v0 = 1; end
        x = variants{v0}.x; series = variants{v0}.series;
    end
catch err
    msgs(end+1) = sprintf("スライド %d の @chart %s: %s (グラフは出しません)", k, id, err.message);
    return
end
if isempty(series), msgs(end+1) = sprintf("スライド %d の @chart %s: 系列がありません (グラフは出しません)", k, id); return; end

% --- 見た目と段階 ---
at = str2double(split(get("at", "0.55,0.15,0.40,0.60"), ","))';
if numel(at) ~= 4 || any(isnan(at)), at = [0.55 0.15 0.40 0.60]; end
build = lower(get("build", "series"));
if ~ismember(build, ["series", "points", "none"]), build = "series"; end
from = str2double(get("from", "1")); if isnan(from), from = 1; end
show = str2double(get("show", "0")); if isnan(show), show = 0; end
switch build
    case "series", nBuild = numel(series);
    case "points", nBuild = numel(x);
    otherwise, nBuild = 0;
end
c = struct(id=id, kind=kind, title=get("title", ""), xlabel=get("xlabel", get("x", "")), ylabel=get("ylabel", ""), ...
    x=x, series={series}, at=at, build=build, from=from, show=show, nBuild=nBuild, ...
    ymin=str2double(get("ymin", "NaN")), ymax=str2double(get("ymax", "NaN")));
if ~isempty(variants)
    c.param = pname; c.paramLabel = get("plabel", pname); c.variants = variants; c.variant = v0 - 1;   % ページは 0 始まり
end
end

function [x, series] = fromFn(name, cfg, k, p, xName, yNames)
% T = fn(cfg, k) か、パラメータがあるとき T = fn(cfg, k, p) (p.<param> = 値)。table か struct(x, series)
f = str2func(name);
if isempty(p), out = f(cfg, k); else, out = f(cfg, k, p); end
x = []; series = {};
if istable(out)
    [x, series] = fromTable(out, xName, yNames);
elseif isstruct(out) && isfield(out, "x")
    x = double(out.x(:)');
    for i = 1:numel(out.series)
        series{end+1} = struct(name=string(out.series(i).name), y=double(out.series(i).y(:)')); %#ok<AGROW>
    end
else
    error("fn は table か struct(x, series) を返してください。");
end
end

function v = paramValue(s)
% "20" → 20 (数), それ以外は文字のまま
d = str2double(s);
if isnan(d), v = string(s); else, v = d; end
end

function v = getField(args, name, default)
if isfield(args, name) && strlength(string(args.(name))) > 0, v = string(args.(name)); else, v = string(default); end
end

function [x, series] = fromTable(T, xName, yNames)
names = string(T.Properties.VariableNames);
if strlength(xName) == 0 || ~ismember(xName, names), xName = names(1); end
if strlength(yNames) == 0
    ys = names(names ~= xName);
else
    ys = strtrim(split(yNames, ","))';
    ys = ys(ismember(ys, names));
end
xv = T.(xName);
if isnumeric(xv), x = double(xv(:)'); else, x = 1:height(T); end
series = {};
for nm = ys
    yv = T.(nm);
    if ~isnumeric(yv), continue; end
    series{end+1} = struct(name=nm, y=double(yv(:)')); %#ok<AGROW>
end
% 横軸が文字 (棒グラフのカテゴリ) のときは、ラベルを系列に添える
if ~isnumeric(xv)
    for i = 1:numel(series), series{i}.labels = string(xv(:)'); end
end
end

function f = findFile(name, cfg)
f = "";
dirs = strings(0, 1);
if isfield(cfg, "scriptFile") && strlength(cfg.scriptFile) > 0, dirs(end+1) = fileparts(cfg.scriptFile); end
if isfield(cfg, "pdfFile") && strlength(cfg.pdfFile) > 0, dirs(end+1) = fileparts(cfg.pdfFile); end
if isfield(cfg, "texFile") && strlength(cfg.texFile) > 0, dirs(end+1) = fileparts(cfg.texFile); end
if isfield(cfg, "outDir") && strlength(cfg.outDir) > 0, dirs(end+1) = cfg.outDir; end
dirs(end+1) = pwd;
if isfile(name), f = slc.toAbs(name); return; end
for d = dirs(:)'                                 % dirs は行ベクトルで育つので (:)' で確実に 1 つずつ
    if strlength(d) > 0 && isfile(fullfile(d, name)), f = fullfile(d, name); return; end
end
end
