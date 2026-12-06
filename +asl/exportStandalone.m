function out = exportStandalone(viewerDir, target, opts)
% EXPORTSTANDALONE  MATLAB なしでブラウザで開ける形に書き出す
%
%   out = asl.exportStandalone(viewerDir, outDir)                   % フォルダ: index.html をダブルクリックで開く
%   out = asl.exportStandalone(viewerDir, "talk.html", Single=true)  % 1 ファイルの HTML (画像と声を埋め込む。メールや LMS で配れる)
%   out = asl.exportStandalone(viewerDir, "site/talk1.html", Shared="asl")   % 複数の資料で共通のスクリプトを 1 か所に
%
%   Shared="asl" のときの置き方 (資料を増やすたびに同じ Shared で呼ぶ。共通のものは上書き):
%       site/asl/            … viewer.css と *.js (共通。版を上げたらここだけ入れ替える)
%       site/talk1.html      … 資料ごとのページ (asl/ と talk1_files/ を参照)
%       site/talk1_files/    … data.js (timeline と character.json) と media/ (スライド・部品・声)
%
%   out = asl.exportStandalone(viewerDir, "talk.html", Single=true, Mp3=true)   % 声を MP3 にして小さくする
%   out = asl.exportStandalone(viewerDir, "talk.html", Single=true, Passphrase="…")   % 閲覧用の合言葉 (0.38.0)
%
%   Passphrase (1 ファイル版だけ。8 文字以上): timeline・キャラクター・画像・声をまとめた JSON を gzip して、SlideCore の
%   slc.cryptFile (PBKDF2-SHA256 20 万回 → AES-256-GCM) で暗号化し、base64 で埋め込む。ページは合言葉の画面 (web/asl-lock.js)
%   を出し、合言葉が合えばブラウザの中 (WebCrypto・DecompressionStream) で戻して読み込む。合言葉はどこにも保存しない。
%   守れるのは「ファイルだけでは中身を読めない」ことまで (合言葉を知る人は開ける。開いた後の録画は防げない)。
%
%   ブラウザは file:// で開いたページからの fetch を許さないので、timeline.json と character.json は
%   data.js (window.ASL_DATA) に埋め込む。1 ファイル版はさらに media/ を data URL (window.ASL_FILES) にする。
%   ページ側は viewer.js の ASL.res がこれらを読む。相棒・マイク・MATLAB からの反応は使えない (声は合成済みのものが出る)。

arguments
    viewerDir string
    target string
    opts.Single logical = false
    opts.Title string = "AnimatedSlide"
    opts.Shared string = ""            % 共通のスクリプトを置くサブフォルダの名前 (target は 〜.html)
    opts.Mp3 logical = false           % 声を MP3 (モノラル 64 kbps) にしてから埋め込む (ffmpeg が要る。1 ファイル版が数分の 1 に)
    opts.Passphrase string = ""        % 閲覧用の合言葉 (1 ファイル版だけ。"" なら暗号化しない)
end
locked = strlength(opts.Passphrase) > 0;
if locked && ~opts.Single, error("asl:lockSingle", "%s", asl.tr("閲覧用の合言葉は 1 ファイルの HTML だけに付けられます")); end
if locked && strlength(opts.Passphrase) < 8, error("asl:shortPass", "%s", asl.tr("合言葉は 8 文字以上にしてください")); end
viewerDir = slc.toAbs(viewerDir);
if opts.Mp3
    [viewerDir, cleanup] = toMp3(viewerDir); %#ok<ASGLU> cleanup は onCleanup。この関数が終わるまで持っておく (一時フォルダを消す)
end
tlFile = fullfile(viewerDir, "timeline.json");
if ~isfile(tlFile), error("asl:noTimeline", "timeline.json がありません: %s (先に書き出してください)", viewerDir); end
tlText = string(asl.readText(tlFile));
tl = jsondecode(tlText);

% character.json も埋め込む
charJs = strings(0, 1);
if isfield(tl, "characters") && isstruct(tl.characters)
    for f = string(fieldnames(tl.characters))'
        p = string(tl.characters.(f).pkg);
        pf = fullfile(viewerDir, p);
        if isfile(pf), charJs(end+1) = jsonencode(char(p)) + ": " + string(asl.readText(pf)); end %#ok<AGROW>
    end
end
dataJs = "window.ASL_DATA = {timeline: " + tlText + ", characters: {" + strjoin(charJs, ", ") + "}};" + newline;

webDir = fullfile(asl.appRoot(), "web");
[js, css] = asl.webScripts();                      % ページが読むファイル (プラグインの JS も。並びはここ 1 か所)
files = [css; js];
html = string(asl.readText(fullfile(webDir, "index.html")));
html = replace(html, "<title>AnimatedSlide</title>", "<title>" + escapeHtml(opts.Title) + "</title>");

if strlength(opts.Shared) > 0
    % 共通フォルダ + 資料ごとのフォルダ
    out = slc.toAbs(target);
    if ~endsWith(lower(out), ".html"), out = out + ".html"; end
    [siteDir, name] = fileparts(out);
    if ~isfolder(siteDir), mkdir(siteDir); end
    sharedDir = fullfile(siteDir, opts.Shared);
    if ~isfolder(sharedDir), mkdir(sharedDir); end
    copyFiles(files, sharedDir);
    filesDir = fullfile(siteDir, name + "_files");
    if isfolder(fullfile(filesDir, "media")), rmdir(fullfile(filesDir, "media"), "s"); end
    if ~isfolder(filesDir), mkdir(filesDir); end
    copyfile(fullfile(viewerDir, "media"), fullfile(filesDir, "media"));
    writeText(fullfile(filesDir, "data.js"), "window.ASL_BASE = " + jsonencode(char(name + "_files/")) + ";" + newline + dataJs);
    rel = @(f) replace(opts.Shared + "/" + f, "\", "/");
    html = asl.pageHtml(html, rel);
    html = replace(html, '<script src="' + rel("viewer.js") + '">', '<script src="' + name + '_files/data.js"></script>' + newline + '<script src="' + rel("viewer.js") + '">');
    writeText(out, html);
elseif ~opts.Single
    outDir = slc.toAbs(target);
    if ~isfolder(outDir), mkdir(outDir); end
    copyfile(fullfile(viewerDir, "media"), fullfile(outDir, "media"));
    copyFiles(files, outDir);
    writeText(fullfile(outDir, "data.js"), dataJs);
    html = asl.pageHtml(html);
    html = replace(html, '<script src="viewer.js">', string('<script src="data.js"></script>') + newline + string('<script src="viewer.js">'));
    out = fullfile(outDir, "index.html");
    writeText(out, html);
else
    files = dir(fullfile(viewerDir, "media", "**", "*"));
    files = files(~[files.isdir]);
    entries = strings(0, 1);
    for i = 1:numel(files)
        full = fullfile(files(i).folder, files(i).name);
        if endsWith(full, ".json"), continue; end
        rel = replace(extractAfter(full, strlength(viewerDir) + 1), filesep, "/");
        entries(end+1) = jsonencode(char(rel)) + ": " + jsonencode(char(dataUrl(full))); %#ok<AGROW>
    end
    filesJs = "window.ASL_FILES = {" + newline + strjoin(entries, "," + newline) + newline + "};" + newline;
    cssText = strjoin(string(arrayfun(@(f) asl.readText(f.src), css, UniformOutput=false)), newline);
    jsText = strjoin(string(arrayfun(@(f) asl.readText(f.src), js, UniformOutput=false)), newline);
    html = replace(html, '<link rel="stylesheet" href="viewer.css">', "<style>" + newline + cssText + newline + "</style>");
    html = regexprep(html, '<script src="[^"]+"></script>\s*', '');
    if ~locked
        html = replace(html, "</body>", "<script>" + newline + dataJs + filesJs + jsText + newline + "</script>" + newline + "</body>");
    else
        % 中身 (timeline・キャラクター・画像・声) は暗号化して埋め込み、ビューワーは ASL_DEFER で待たせる (asl-lock.js が開いてから ASL.load)
        payload = '{"data": {"timeline": ' + tlText + ', "characters": {' + strjoin(charJs, ", ") + '}}, "files": {' + newline + ...
            strjoin(entries, "," + newline) + newline + '}}';
        lang = "ja";
        if isfield(tl, "config") && isfield(tl.config, "pageLang") && string(tl.config.pageLang) == "en", lang = "en"; end
        lockJs = "window.ASL_LOCK = {lang: " + jsonencode(char(lang)) + ', data: "' + lockData(payload, opts.Passphrase) + '"};' + newline;
        lockCss = string(asl.readText(fullfile(webDir, "asl-lock.css")));
        html = replace(html, "</head>", "<style>" + newline + lockCss + newline + "</style>" + newline + "</head>");
        html = replace(html, "</body>", "<script>" + newline + "window.ASL_DEFER = true;" + newline + jsText + newline + "</script>" + newline + ...
            "<script>" + newline + lockJs + string(asl.readText(fullfile(webDir, "asl-lock.js"))) + newline + "</script>" + newline + "</body>");
    end
    out = slc.toAbs(target);
    if ~endsWith(lower(out), ".html"), out = out + ".html"; end
    d = fileparts(out);
    if strlength(d) > 0 && ~isfolder(d), mkdir(d); end
    writeText(out, html);
end
end

function b = lockData(payload, pass)
% 中身 (JSON の文字列) → gzip → slc.cryptFile (SLCENC1) → base64。途中のファイルは非公開の一時フォルダに置き、必ず消す
d = fullfile(asl.privateTmp(), "lock-" + string(datetime("now", Format="HHmmssSSS")));
mkdir(d);
c = onCleanup(@() rmdir(d, "s"));
plain = fullfile(d, "payload.json");
writeText(plain, payload);
gz = string(gzip(plain, d));
delete(plain);
encf = fullfile(d, "payload.enc");
slc.cryptFile("encrypt", gz(1), encf, Passphrase=pass);
fid = fopen(encf, "r"); raw = fread(fid, "*uint8"); fclose(fid);
b = string(matlab.net.base64encode(raw));
clear c
end

function copyFiles(files, dstDir)
% asl.webScripts のファイルを、ページから見た相対パス (plugins/<id>/… も) のまま写す
for f = files'
    dst = fullfile(dstDir, f.rel);
    if ~isfolder(fileparts(dst)), mkdir(fileparts(dst)); end
    copyfile(f.src, dst);
    fileattrib(dst, "+w");      % 読み取り専用のもと (ツールボックスで入れた web/) から写したとき
end
end

function writeText(file, txt)
fid = fopen(file, "w", "n", "UTF-8");
fprintf(fid, "%s", txt);
fclose(fid);
end

function s = escapeHtml(s)
s = replace(string(s), ["&", "<", ">"], ["&amp;", "&lt;", "&gt;"]);
end

function [outDir, cleanup] = toMp3(viewerDir)
% 声 (media/**/*.wav) を MP3 にした写しを一時フォルダに作り、timeline.json の参照も書き換える。
% 代理モードの資料は声が大半なので、1 ファイル版が数分の 1 になる (ffmpeg が無ければそのまま)。
outDir = viewerDir; cleanup = [];
ff = getenv("ASL_FFMPEG"); if strlength(ff) == 0, ff = "ffmpeg"; end       % 設定の［ffmpeg のパス］(アプリが環境変数で渡す)
[st, ~] = system(shellQuote(ff) + " -version");
if st ~= 0, warning("asl:noFfmpeg", "ffmpeg が無いので、声は WAV のまま埋め込みます。"); return; end
wavs = dir(fullfile(viewerDir, "media", "**", "*.wav"));
if isempty(wavs), return; end
tmp = fullfile(tempdir, "asl-mp3-" + string(datetime("now", Format="HHmmssSSS")));
copyfile(viewerDir, tmp);
cleanup = onCleanup(@() rmdir(tmp, "s"));
tlFile = fullfile(tmp, "timeline.json");
txt = string(asl.readText(tlFile));
for i = 1:numel(wavs)
    rel = extractAfter(fullfile(wavs(i).folder, wavs(i).name), strlength(viewerDir) + 1);
    src = fullfile(tmp, rel);
    dst = regexprep(src, '\.wav$', '.mp3');
    [st, msg] = system(sprintf('%s -y -loglevel error -i %s -ac 1 -b:a 64k %s', shellQuote(ff), shellQuote(src), shellQuote(dst)));
    if st ~= 0, warning("asl:mp3", "MP3 にできませんでした (%s): %s", rel, msg); continue; end
    delete(src);
    relUrl = replace(rel, filesep, "/");                              % timeline の参照だけを、変換できたものだけ書き換える (本文の ".wav" は触らない)
    txt = replace(txt, jsonencode(char(relUrl)), jsonencode(char(regexprep(relUrl, '\.wav$', '.mp3'))));
end
writeText(tlFile, txt);
outDir = tmp;
end

function q = shellQuote(p)
% コマンドラインの引数 (Linux/macOS は ' で囲む。$・` などが展開されない。Windows は " で囲む)
p = char(p);
if ispc, q = ['"' p '"']; else, q = ['''' replace(p, '''', '''\''''') '''']; end   % ' → '\'' (bash)
end

function u = dataUrl(file)
[~, ~, ext] = fileparts(file);
switch lower(ext)
    case ".png", mime = "image/png";
    case {".jpg", ".jpeg"}, mime = "image/jpeg";
    case ".gif", mime = "image/gif";
    case ".webp", mime = "image/webp";
    case ".avif", mime = "image/avif";
    case ".bmp", mime = "image/bmp";
    case ".webm", mime = "video/webm";
    case ".mp4", mime = "video/mp4";
    case ".m4a", mime = "audio/mp4";
    case ".svg", mime = "image/svg+xml";
    case ".wav", mime = "audio/wav";
    case ".mp3", mime = "audio/mpeg";
    case ".ogg", mime = "audio/ogg";
    otherwise, mime = "application/octet-stream";
end
fid = fopen(file, "r"); b = fread(fid, "*uint8"); fclose(fid);
u = "data:" + mime + ";base64," + string(matlab.net.base64encode(b));
end
