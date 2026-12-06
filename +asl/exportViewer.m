function [tl, msgs] = exportViewer(cfg, S, T, viewerDir, opts)
% EXPORTVIEWER  発表用のフォルダ (ページ・素材・timeline.json) を作る
%
%   [tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir)
%   [tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir, Progress=@(k, n, what) ..., Imgs=imgs)
%
%   cfg       : asl.defaultConfig の設定 (pdfFile, outDir, width, height, pointer*)
%   S, T      : asl.readScript のセリフ table と @ 行の table
%   viewerDir : 出力先 (ふつう <outDir>/viewer)。web/ のテンプレートをコピーし、media/ に素材を置く
%   Imgs      : スライド画像 (省略すると <outDir>/slides の slideNN.png。なければ slc.pdfToImages で作る)
%
%   tl   : timeline.json と同じ内容の構造体
%   msgs : 警告 (見つからない語など)

arguments
    cfg struct
    S table
    T table
    viewerDir string
    opts.Progress = []
    opts.Imgs string = strings(0, 1)
end
prog = opts.Progress;
if isempty(prog), prog = @(varargin) []; end
msgs = strings(0, 1);

% --- スライド画像 ---
imgs = opts.Imgs;
if isempty(imgs)
    imgDir = fullfile(cfg.outDir, "slides");
    n = pdfinfo(cfg.pdfFile).NumPages;
    imgs = string(fullfile(imgDir, compose("slide%02d.png", (1:n)')));
    stale = ~all(isfile(imgs));
    if ~stale                                    % PDF を組版し直していたら画像も作り直す
        p = dir(cfg.pdfFile); q = dir(imgs(1));
        stale = ~isempty(p) && ~isempty(q) && p.datenum > q.datenum;
    end
    if stale
        prog(0, n, "スライドを画像にしています…");
        [imgs, m] = slc.pdfToImages(cfg.pdfFile, imgDir, cfg);
        if strlength(m) > 0, msgs(end+1) = m; end
    end
end
n = numel(imgs);
if height(S) < n, S = [S; slc.emptyScript(n - height(S))]; S.slide = (1:height(S))'; end

% --- ポインタの位置と段階 ---
prog(0, n, "ポインタの位置を探しています…");
[P, cb, ctx, m] = asl.pointerOnly(S, imgs, cfg);
msgs = [msgs; m(:)];
[steps, m] = asl.buildSteps(S, P, T);                % 宣言だけのプラグイン (@theme など) もここで展開
msgs = [msgs; m(:)];
[steps, m] = sayInLang(steps, string(field(cfg, "audioLang", "ja")));   % 英語の声なら @say / @cue say= の en= を使う
msgs = [msgs; m(:)];
slideText = repmat(struct(title="", body={strings(0, 1)}), n, 1);   % 相棒・絵コンテの手がかり (PDF の文字)
if ~isempty(ctx)
    for k = 1:n
        try
            [t, b] = slc.slideText(ctx, k);
            slideText(k).title = t; slideText(k).body = b(:)';
        catch
        end
    end
end

% --- プラグイン (@chart・@bg など。asl.plugins): データと素材を用意し、要る段階を足す ---
srcDirs = strings(1, 0);                              % 素材のファイルを探す場所 (台本 → PDF → tex → 出力先 → pwd。グラフの CSV と同じ)
for f = ["scriptFile", "pdfFile", "texFile"]
    if isfield(cfg, f) && strlength(cfg.(f)) > 0, srcDirs(end+1) = string(fileparts(slc.toAbs(cfg.(f)))); end %#ok<AGROW>
end
srcDirs = unique([srcDirs, string(cfg.outDir), string(pwd)], "stable");
pctx = @(id, nSteps) struct(viewerDir=string(viewerDir), mediaDir=string(fullfile(viewerDir, "media", id)), srcDirs=srcDirs, ...
    nSlides=n, nSteps=nSteps);                        % nSteps = ここまでに決まった段階の数 (本体 + 先に処理したプラグイン)
used = strings(1, 0);
Pl = asl.plugins();
for k = 1:n
    fxIds = string(fieldnames(steps(k).fx))';
    [~, ord] = sort(arrayfun(@(id) pluginOrder(Pl, id), fxIds));    % プラグインの order の順に (グラフの段階を足してからクイズを置く)
    for id = fxIds(ord)
        try
            obj = asl.pluginFor(steps(k).fx.(id).kind);
        catch err
            msgs(end+1) = sprintf("スライド %d: プラグイン %s を作れませんでした: %s", k, id, err.message); %#ok<AGROW>
            steps(k).fx = rmfield(steps(k).fx, id); continue
        end
        if isempty(obj), steps(k).fx = rmfield(steps(k).fx, id); continue; end
        [items, ns, m] = obj.export(steps(k).fx.(id).items, k, cfg, pctx(id, steps(k).nSteps));
        msgs = [msgs; m(:)]; %#ok<AGROW>
        steps(k).nSteps = max(steps(k).nSteps, ns);
        if isa(obj, "asl.LivePlugin")                 % MATLAB のコードのプラグイン: ページは組み込みの live が描く (plugin = id)
            steps(k).fx = rmfield(steps(k).fx, id);
            if ~isfield(steps(k).fx, "live"), steps(k).fx.live = {}; end
            steps(k).fx.live = [steps(k).fx.live, items];
            if ~isempty(items), used = union(used, "live", "stable"); end
            continue
        end
        steps(k).fx.(id) = items;
        if ~isempty(items), used = union(used, id, "stable"); end
    end
end
% スライドを描く場所 (プラグインの layout。背景の余白など)。元の画像の中のスライドの範囲は cbImg に残す (ページが切り出す)
cbImg = cb;
for p = Pl'
    try, obj = asl.pluginFor(p.id); catch, obj = []; end
    if isempty(obj), continue; end                    % 許可されていない MATLAB のコードのプラグインなど
    for k = 1:n
        items = {};
        if isfield(steps(k).fx, p.id), items = steps(k).fx.(p.id); end
        cb(k, :) = obj.layout(cb(k, :), k, items, cfg);
    end
end

% --- 役 (メイン = プレゼンター、サブ = アシスタント。姿と声。0.24.0。asl.roles) ---
R = asl.roles(cfg);
msgs = [msgs; R.msgs(:)];
% --- サブが学生の代わりに質問する (buddyAsks): 数枚ごとに、最後の段階で質問する @cue を足す ---
if R.buddyAsks
    [steps, m] = asl.studentQuestions(slideText, steps, cfg, prog);
    msgs = [msgs; m(:)];
end

% --- ページと素材をコピー ---
webDir = fullfile(asl.appRoot(), "web");
copyPage(webDir, viewerDir);

% --- ロゴ (MSIP Lab。発表画面の隅に出す) ---
logoSrc = "";
if isfield(cfg, "logo") && cfg.logo ~= "off"
    src = asl.logoFile();
    if isfield(cfg, "logoFile") && strlength(cfg.logoFile) > 0 && isfile(cfg.logoFile), src = cfg.logoFile; end
    if isfile(src)
        [~, ~, ext] = fileparts(src);
        logoSrc = "media/logo" + ext;
        copyIfChanged(src, fullfile(viewerDir, logoSrc));
    else
        msgs(end+1) = "ロゴの画像がありません: " + src;
    end
end

% --- キャラクター (役の姿と、@char で指定されたもの) ---
ids = R.ids;
cast = R.cast; castIds = R.ids;
if ~isempty(T)
    Rc = T(T.kind == "char", :);
    for i = 1:height(Rc), p = Rc.pos{i}; if ~isempty(p), ids(end+1) = p(1); end, end %#ok<AGROW>
end
ids = unique([ids(:); castIds(:)], "stable");
characters = struct();
usedKeys = strings(0, 1);
for id = ids'
    try
        [c, folder] = asl.loadCharacter(id);
    catch e
        msgs(end+1) = "キャラクター " + id + " を読めません: " + e.message; continue %#ok<AGROW>
    end
    key = string(c.id);
    dst = fullfile(viewerDir, "media", "characters", key);
    copyIfChanged(fullfile(folder, "character.json"), fullfile(dst, "character.json"));
    for layer = string(fieldnames(c.parts))'
        p = c.parts.(layer);
        if ischar(p) || isstring(p), files = string(p); else, files = string(struct2cell(p)); end
        for f = files(:)'
            if strlength(f) == 0, continue; end
            copyIfChanged(fullfile(folder, f), fullfile(dst, f));
        end
    end
    pos = cfg.charPos; scale = cfg.charScale;
    characters.(matlab.lang.makeValidName(key)) = struct(id=key, pkg="media/characters/" + key + "/character.json", pos=pos, scale=scale, name=string(c.name));
    usedKeys(end+1) = key; %#ok<AGROW>
end
% 前の書き出しで使った姿のうち、今は使わないものを消す (0.46.1。1 ファイルの HTML・.aslpres は media を全部入れるので、
% 姿を変えても前の姿 (似顔絵など) が配る資料に残っていた)
charRoot = fullfile(viewerDir, "media", "characters");
if isfolder(charRoot)
    for d = dir(charRoot)'
        if d.isdir && ~startsWith(d.name, ".") && ~ismember(string(d.name), usedKeys)
            rmdir(fullfile(d.folder, d.name), "s");
        end
    end
end
% 役の名前は characters のフィールド名にそろえる (ページは characters[名前] で引く。"portrait-x" は "portrait_x" になる)
% src (姿を読んだフォルダ) は timeline に書かない (ページは使わず、この PC のパスが配る資料に入っていた。0.27.3)
for role = ["main", "buddy"]
    if isempty(cast.(role)), continue; end
    if strlength(cast.(role).char) > 0, cast.(role).char = string(matlab.lang.makeValidName(cast.(role).char)); end   % 声だけ ("") はそのまま
    if isfield(cast.(role), "src"), cast.(role) = rmfield(cast.(role), "src"); end
end
mediaDir = fullfile(viewerDir, "media", "slides");
if ~isfolder(mediaDir), mkdir(mediaDir); end
rel = strings(n, 1);
for k = 1:n
    prog(k, n, "素材をコピーしています…");
    rel(k) = "media/slides/" + sprintf("slide%02d.png", k);
    copyIfChanged(imgs(k), fullfile(viewerDir, rel(k)));
end

% --- キャラクターのセリフの音声 (声の合成と口パクの包絡線) ---
[steps, m] = asl.preSynthesize(steps, cfg, viewerDir, prog);
msgs = [msgs; m(:)];

% --- メインの声の読み上げ (mainVoice = "synth": セリフ全体を合成し、[*語] の時刻を求める / "takes": 吹き込み) ---
narr = cell(n, 1);
if ismember(R.mainVoice, ["synth", "takes"])                       % どちらも自動で読み進める
    [narr, m] = asl.narrationAudio(S, cfg, viewerDir, prog);
    msgs = [msgs; m(:)];
end

% --- 発表画面の言語 (案内・キーの一覧・音声合成の表示。"" なら音声の言語) ---
pageLang = string(field(cfg, "pageLang", ""));
if strlength(pageLang) == 0, pageLang = string(field(cfg, "audioLang", "ja")); end
if ~ismember(pageLang, ["ja", "en"]), pageLang = "ja"; end

% --- 使った音声合成の表示 (声を 1 つでも作ったとき。ページが画面の隅と始める前の案内に出す) ---
ttsCredit = "";
narrSynth = any(cellfun(@(x) ~isempty(x) && (~isfield(x, "synth") || x.synth), narr));   % 吹き込み (synth = false) だけなら表示しない
charVoiced = false;
for k = 1:n
    for i = 1:numel(steps(k).cues), charVoiced = charVoiced || isfield(steps(k).cues{i}, "audio"); end
    for i = 1:numel(steps(k).enter), charVoiced = charVoiced || isfield(steps(k).enter{i}, "audio"); end
end
credits = strings(0, 1);
if narrSynth                                                     % メインの声 (設定の「声 (音声合成)」)
    [v, tool] = asl.findTts(cfg); credits(end+1) = asl.ttsCredit(v, tool, pageLang);
end
if charVoiced                                                    % サブの声
    [v, tool] = asl.charVoiceConfig(cfg); credits(end+1) = asl.ttsCredit(v, tool, pageLang);
end
credits = unique(credits(strlength(credits) > 0), "stable");
if ~isempty(credits)
    ttsCredit = join(credits, " / ");
    msgs(end+1) = ttsCredit + " (発表画面に表示します)";
end

% --- timeline.json ---
slides = cell(n, 1);
for k = 1:n
    [txJa, mkJa] = slc.parseMarkers(S.text(k));
    [txEn, mkEn] = slc.parseMarkers(S.textEn(k));
    slides{k} = struct(k=k, img=rel(k), cb=cb(k, :), cbImg=cbImg(k, :), nSteps=steps(k).nSteps, ...
        text=struct(ja=txJa, en=txEn), ...
        textMarks=struct(ja={num2cell([mkJa.pos])}, en={num2cell([mkEn.pos])}), ...   % 印の位置 (字幕を段階ごとに分ける。subtitle = "script")
        pointer={steps(k).pointer}, cues={steps(k).cues}, enter={steps(k).enter}, fx=fxOut(steps(k).fx), ...
        slideText=struct(title=slideText(k).title, body={cellstr(slideText(k).body)}));
    if ~isempty(narr{k}), slides{k}.narration = narr{k}; end
end
tl = struct(version=1, generator="AnimatedSlide " + asl.version(), size=[cfg.width cfg.height], lang=cfg.audioLang, ...
    config=struct(pointerShape=cfg.pointerShape, pointerColor=cfg.pointerColor, pointerSize=cfg.pointerSize, ...
        sayMode=cfg.sayMode, subtitle=cfg.subtitle, character=legacyChar(R), cast=cast, ...
        subMaxChars=field(cfg, "subMaxChars", 40), subMaxCharsEn=field(cfg, "subMaxCharsEn", 80), subRate=field(cfg, "subRate", 8), subRateEn=field(cfg, "subRateEn", 15), ...
        logo=cfg.logo, logoSrc=logoSrc, logoOpacity=cfg.logoOpacity, charBackdrop=field(cfg, "charBackdrop", "on"), ...
        narrator=R.narrator, narrationAuto=field(cfg, "narrationAuto", true), narrationGap=field(cfg, "narrationGap", 1.0), ...
        narrationLock=field(cfg, "narrationLock", false), narrationSkipSilent=field(cfg, "narrationSkipSilent", false), narrationHoldSilent=field(cfg, "narrationHoldSilent", false), ...
        audioLang=cfg.audioLang, subLangs=field(cfg, "subLangs", "none"), ttsCredit=ttsCredit, pageLang=pageLang, ...
        slideOverview=logical(field(cfg, "slideOverview", false)), ...
        plugins={cellstr(used)}), ...
    characters=characters, slides={slides});
[~, pd] = asl.pluginSettings();                    % プラグインの設定 (グラフの配色など) は config.<名前> でページへ
for f = string(fieldnames(pd))'
    tl.config.(f) = field(cfg, f, pd.(f));
end
for p = Pl'                                          % 資料全体の値 (設定のファイルをコピーした先など)
    try, obj = asl.pluginFor(p.id); catch, obj = []; end
    if isempty(obj), continue; end
    [conf, m] = obj.exportConfig(cfg, pctx(p.id, 1));
    msgs = [msgs; m(:)]; %#ok<AGROW>
    for f = string(fieldnames(conf))', tl.config.(f) = conf.(f); end
end
asl.writeTimeline(tl, fullfile(viewerDir, "timeline.json"));
end

function o = pluginOrder(P, fxId)
% steps(k).fx のフィールド名 (id を makeValidName したもの) から、そのプラグインの order
o = 1000;
for p = P'
    if string(matlab.lang.makeValidName(p.id)) == fxId, o = p.order; return; end
end
end

function v = field(cfg, name, default)
if isfield(cfg, name), v = cfg.(name); else, v = default; end
end

function [steps, msgs] = sayInLang(steps, lang)
% キャラクターのセリフ (@say の文・@cue の say=) を音声の言語に合わせる (0.16.2)。
% 英語の声 (audioLang = "en") のとき、en="…" があればそれを使う (声・吹き出し・字幕とも)。
% 無ければそのまま (日本語を英語の声が読むことになるので知らせる)。日本語の声のときは en= を使わない。
msgs = strings(0, 1);
if lang ~= "en", return; end
missing = 0;
for k = 1:numel(steps)
    for i = 1:numel(steps(k).enter)
        e = steps(k).enter{i};
        if e.kind ~= "say" || ~isfield(e.args, "text"), continue; end
        if isfield(e.args, "en") && strlength(string(e.args.en)) > 0, e.args.text = string(e.args.en); steps(k).enter{i} = e;
        elseif hasJapanese(e.args.text), missing = missing + 1; end      % 英語で書いたセリフ (英語版の台本) はそのまま
    end
    for i = 1:numel(steps(k).cues)
        c = steps(k).cues{i};
        if ~isfield(c.args, "say") || strlength(string(c.args.say)) == 0, continue; end
        if isfield(c.args, "en") && strlength(string(c.args.en)) > 0, c.args.say = string(c.args.en); steps(k).cues{i} = c;
        elseif hasJapanese(c.args.say), missing = missing + 1; end
    end
end
if missing > 0
    msgs(end+1) = sprintf("音声の言語が English ですが、英語 (en=) の無いキャラクターのセリフが %d 個あります (@say … en=""…"" / @cue … say=""…"" en=""…"" で書けます)。", missing);
end
end

function tf = hasJapanese(t)
% かな・カタカナ・漢字を含むか (英語の声で読めない文)
tf = ~isempty(regexp(char(string(t)), '[\x{3040}-\x{30FF}\x{4E00}-\x{9FFF}]', 'once'));
end

function f = fxOut(fx)
% timeline の slides[k].fx: プラグインの id → 項目の並び (セル。jsonencode が 1 つでも配列にするように)
f = struct();
for id = string(fieldnames(fx))'
    if ~isempty(fx.(id)), f.(id) = fx.(id); end      % セルは 1 つでも配列になる
end
end

function copyPage(webDir, dstDir)
% ページ (index.html) と、asl.webScripts の JS / CSS (プラグインのものは plugins/<id>/ に) を写す
if ~isfolder(dstDir), mkdir(dstDir); end
[js, css] = asl.webScripts();
for f = [js; css]'
    copyIfChanged(f.src, fullfile(dstDir, f.rel));
end
% ブラウザ (uihtml の Chromium) がスクリプトを古いままキャッシュしないよう、版の印を付ける
v = string(datetime("now", Format="yyyyMMddHHmmss"));
html = asl.pageHtml(string(asl.readText(fullfile(webDir, "index.html"))), @(rel) rel + "?v=" + v);
fid = fopen(fullfile(dstDir, "index.html"), "w", "n", "UTF-8"); fprintf(fid, "%s", html); fclose(fid);
end

function copyIfChanged(src, dst)
% 大きさと更新日時が同じならコピーしない (再書き出しを速く)
a = dir(src); b = dir(dst);
if ~isempty(b) && a.bytes == b.bytes && abs(a.datenum - b.datenum) < 2 / 86400, return; end
d = fileparts(dst);
if strlength(d) > 0 && ~isfolder(d), mkdir(d); end
if isfile(dst), fileattrib(dst, "+w"); end
copyfile(src, dst);
fileattrib(dst, "+w");          % ツールボックス (.mltbx) で入れたファイルは読み取り専用のことがあり、写しにも付いてくる
end

function id = legacyChar(R)
% 0.23 までのページ (cast を読まない) 向けの config.character: サブの姿、無ければメインの姿
id = R.buddyChar; if strlength(id) == 0, id = R.mainChar; end
end
