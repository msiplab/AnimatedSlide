function [proj, msgs] = exportForVoicedSlide(cfg, dest)
% EXPORTFORVOICEDSLIDE  VoicedSlide でそのまま開いて動画にできる形に書き出す (キャラクター・グラフの @ 行を除く)
%
%   proj = asl.exportForVoicedSlide(cfg)                 % <outDir>/voicedslide/<名前>_project.json
%   [proj, msgs] = asl.exportForVoicedSlide(cfg, dest)
%
%   書くもの (dest の中):
%     <名前>.pdf            … スライド。tex で書いた資料は @ 行を落として組み直したもの
%                              (環境変数 ASL_DROP_DIRECTIVES=1 で aslnarration.sty の \aslchar などが何も書かない。
%                              添付のセリフは日本語・英語・\pointhere だけになり、VoicedSlide が読める)
%     <名前>_script.md      … 台本 (.md) で書いた資料のとき: @char / @cue などを抜いた台本 (asl.readDirectives)
%                              tex・pptx のセリフを台本に移したとき (cfg.scriptFrom = "script"。0.33.0) も台本を渡し、
%                              tex はセリフも添付せずに組み直す。台本の [*@名前] は元の PDF の位置で [*x,y] にする
%                              PowerPoint (cfg.pptxFile) のときは、ノートから @ 行を抜いた台本 (@click の段階のページは PDF のまま)
%     <名前>_dict.csv       … 読み替え辞書 (cfg.dictFile があれば)
%     <名前>_project.json   … VoicedSlide の設定 (slc.defaultConfig にある項目だけ。声・指し棒・字幕など)。
%                              VoicedSlide の［プロジェクトを開く…］で開く。声はキャラクターの声 (charVoice*)。
%                              pyopenjtalk などのコマンドの声は ttsCommand と synthBadgeText (Mei の表示) も書く
%   VoicedSlide は変えない (2 つのアプリを独立させる)。新しい設定項目は無い。

arguments
    cfg struct
    dest string = ""
end
msgs = strings(0, 1);
if strlength(cfg.pdfFile) == 0 || ~isfile(cfg.pdfFile)
    error("asl:exportForVoicedSlide", "PDF がありません: %s", cfg.pdfFile);
end
if strlength(dest) == 0, dest = fullfile(cfg.outDir, "voicedslide"); end
dest = slc.toAbs(dest);
if ~isfolder(dest), mkdir(dest); end
[~, name] = fileparts(cfg.pdfFile);
pdf = fullfile(dest, name + ".pdf");
script = "";

% セリフを台本 (.md) に移したとき (設定の［セリフの元］= 台本。0.33.0) は、tex・pptx のセリフではなく台本を渡す
fromScript = string(asl.getf(cfg, "scriptFrom", "auto")) == "script" && strlength(cfg.scriptFile) > 0 && isfile(cfg.scriptFile);
hasPptx = isfield(cfg, "pptxFile") && strlength(cfg.pptxFile) > 0 && isfile(cfg.pptxFile);
if strlength(cfg.texFile) > 0 && isfile(cfg.texFile)
    compileWithoutDirectives(cfg.texFile, pdf, fromScript);
    if fromScript, msgs(end+1) = "tex を @ 行とセリフなしで組み直しました (セリフは台本から)";
    else, msgs(end+1) = "tex を @ 行なしで組み直しました (セリフは PDF に埋め込み)"; end
else
    copyfile(cfg.pdfFile, pdf);
end
side = fullfile(dest, name + ".s2v");                  % 前に tex から書き出した残り (PDF の横の .s2v) を消す
if isfile(side), delete(side); end
if hasPptx && ~fromScript
    [~, info] = slc.readPptxNotes(cfg.pptxFile);
    notes = fullfile(asl.privateTmp(), "pptx_notes.md");
    fid = fopen(notes, "w", "n", "UTF-8"); fprintf(fid, "%s\n", info.script); fclose(fid);
    script = fullfile(dest, name + "_script.md");
    T = asl.readDirectives(notes, script);
    delete(notes);
    msgs(end+1) = sprintf("PowerPoint のノートから @ 行を %d 行抜いた台本にしました", height(T));
elseif (fromScript || strlength(cfg.texFile) == 0) && strlength(cfg.scriptFile) > 0 && isfile(cfg.scriptFile)
    [~, ~, ext] = fileparts(cfg.scriptFile);
    if lower(ext) == ".csv"
        script = fullfile(dest, name + "_script.csv");
        copyfile(cfg.scriptFile, script);
    else
        script = fullfile(dest, name + "_script.md");
        T = asl.readDirectives(cfg.scriptFile, script);
        msgs(end+1) = sprintf("台本から @ 行を %d 行抜きました", height(T));
        if fromScript, anchorsToXy(script, cfg); end
    end
elseif strlength(cfg.texFile) == 0
    msgs(end+1) = "台本がありません (VoicedSlide でセリフを書いてください)";
end

dict = "";
if strlength(cfg.dictFile) > 0 && isfile(cfg.dictFile)
    dict = fullfile(dest, name + "_dict.csv");
    if ~strcmp(slc.toAbs(cfg.dictFile), dict), copyfile(cfg.dictFile, dict); end
end

v = slc.defaultConfig();
f = string(fieldnames(v))';
for n = f
    if isfield(cfg, n) && ~endsWith(n, ["File", "Dir"]), v.(n) = cfg.(n); end
end
v.pdfFile = string(pdf);
v.scriptFile = string(script);
v.dictFile = string(dict);
v.texFile = "";
v.outDir = string(fullfile(dest, name + "_out"));
[v, m] = charVoice(v, cfg);
msgs = [msgs; m];
proj = string(fullfile(dest, name + "_project.json"));
slc.saveProject(proj, v);
end

function [v, msgs] = charVoice(v, cfg)
% 声はキャラクターの声 (代理モードで読む声。asl.charVoiceConfig と同じ規則) にする。
% 外部コマンドの声 (pyopenjtalk など) は、この PC のコマンドと、動画の「合成音声」の印の文字も書く
% (何もしないと VoicedSlide の印はコマンドの名前 "python" になり、Mei (CC BY 3.0) の表示義務を満たさない)
msgs = strings(0, 1);
if isfield(cfg, "charVoiceEngine") && strlength(cfg.charVoiceEngine) > 0, v.ttsEngine = cfg.charVoiceEngine; end
if isfield(cfg, "charVoice") && strlength(cfg.charVoice) > 0, v.voice = cfg.charVoice; end
if isfield(cfg, "charRate") && cfg.charRate > 0, v.rate = cfg.charRate; end
if v.ttsEngine ~= "command" || (contains(v.ttsCommand, "{in}") && contains(v.ttsCommand, "{out}")), return; end
[v2, tool] = asl.findTts(v);
if tool == ""
    msgs(end+1) = "キャラクターの声 (外部コマンド) が見つかりません。VoicedSlide の設定で声を選んでください";
    return
end
v.ttsCommand = v2.ttsCommand;
label = tool;
if tool == "pyopenjtalk", label = slc.ojtCredit(v); end      % 声 (Mei / M001) の表示 (CC BY 3.0)
v.synthBadgeText = "合成音声: " + label;                % VoicedSlide の項目 (vs.defaultConfig。vs.loadProject が読む)
if v.audioLang == "en", v.synthBadgeText = "Synthetic voice: " + label; end
msgs(end+1) = "声: " + tool + " (この PC のコマンドを設定に書きました。ほかの PC では VoicedSlide の設定で声を選び直してください)";
end

function compileWithoutDirectives(tex, pdf, dropNarration)
% @ 行を落とす印 (ASL_DROP_DIRECTIVES) を付けて、別の jobname で組版し、PDF だけを持ってくる。
% dropNarration なら、セリフも添付しない (S2V_DROP_NARRATION。SlideCore 0.16.1 の s2vnarration.sty。セリフは台本から)
[folder, base] = fileparts(slc.toAbs(tex));
job = base + "-voicedslide";
old = getenv("ASL_DROP_DIRECTIVES");
setenv("ASL_DROP_DIRECTIVES", "1");
c1 = onCleanup(@() setenv("ASL_DROP_DIRECTIVES", old));
oldN = getenv("S2V_DROP_NARRATION");
setenv("S2V_DROP_NARRATION", string(double(dropNarration)));
c3 = onCleanup(@() setenv("S2V_DROP_NARRATION", oldN));
styDir = fullfile(asl.appRoot(), "latex");
s2vSty = fullfile(slc.coreRoot(), "latex");
oldTi = getenv("TEXINPUTS");
setenv("TEXINPUTS", replace(styDir, "\", "/") + "//" + pathsep + replace(s2vSty, "\", "/") + "//" + pathsep + oldTi);
c2 = onCleanup(@() setenv("TEXINPUTS", oldTi));
opts = "-lualatex -interaction=nonstopmode";
if isfile(fullfile(folder, "latexmkrc")) || isfile(fullfile(folder, ".latexmkrc")), opts = ""; end
cdCmd = "cd"; if ispc, cdCmd = "cd /d"; end
out = fullfile(folder, job + ".pdf");
if isfile(out), delete(out); end                   % 印の有無は latexmk に見えないので、毎回組み直す
[st, msg] = system(sprintf('%s "%s" && latexmk %s -jobname="%s" "%s.tex"', cdCmd, folder, opts, job, base));
if st ~= 0 || ~isfile(out)
    error("asl:exportForVoicedSlide", "tex の組版に失敗しました (%s):\n%s", tex, string(msg));
end
movefile(out, pdf, "f");
side = fullfile(folder, job + ".s2v");             % pdfdetach の無い PC 用の横置き (VoicedSlide は <名前>.s2v を見る)
[pd, pn] = fileparts(pdf);
if isfile(side), movefile(side, fullfile(pd, pn + ".s2v"), "f"); end
for x = dir(fullfile(folder, job + ".*"))'        % 途中のファイル (aux・log・nav・fdb_latexmk など。この jobname だけのもの)
    delete(fullfile(folder, x.name));
end
end

function anchorsToXy(script, cfg)
% 台本の [*@名前] (tex の \pointhere) を [*x,y] にする。VoicedSlide 用の PDF にはセリフも位置も添付しないため
% (位置は元の PDF から読む。同じスライドの位置、無ければ同じ名前の最初の位置。slc.anchorPoint と同じ)
try
    n = pdfinfo(cfg.pdfFile).NumPages;
    [~, A] = slc.readPdfNarration(cfg.pdfFile, n, slc.popplerTool(cfg, "pdfdetach"));
catch
    return
end
if isempty(A) || height(A) == 0, return; end
lines = splitlines(string(asl.readText(script)));
k = 0;
for i = 1:numel(lines)
    h = regexp(lines(i), '^#+\s*(?:slide|スライド)?\s*(\d+)', 'tokens', 'once', 'ignorecase');
    if ~isempty(h), k = str2double(h(1)); continue; end
    [tok, sp] = regexp(lines(i), '\[\*@([^\]|]+)\]', 'tokens', 'split');
    if isempty(tok), continue; end
    out = sp(1);
    for j = 1:numel(tok)
        nm = strtrim(tok{j}(1));
        r = find(A.page == k & A.name == nm, 1);
        if isempty(r), r = find(A.name == nm, 1); end
        if isempty(r), out = out + "[*@" + nm + "]"; else, out = out + sprintf("[*%.3f,%.3f]", A.x(r), A.y(r)); end
        out = out + sp(j + 1);
    end
    lines(i) = out;
end
fid = fopen(script, "w", "n", "UTF-8");
c = onCleanup(@() fclose(fid));
fprintf(fid, "%s", strjoin(lines, newline));
end
