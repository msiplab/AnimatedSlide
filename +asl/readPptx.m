function [S, T, info] = readPptx(pptxFile, nSlides, outDir)
% READPPTX  PowerPoint (.pptx) のノートからセリフと @ 行を読む
%
%   [S, T, info] = asl.readPptx("lecture.pptx", nSlides, outDir)
%
%   ノートは台本 (.md) の 1 枚分と同じ書き方 ([*語]・@en・@rate、@char・@quiz などの @ 行)。
%   「@click」だけの行で、アニメーションのクリックの段階ごとのページに分ける (slc.readPptxNotes)。
%   S, T : asl.readScript と同じ。info : slc.readPptxNotes の info (anim は slc.pptxToPdf に渡す)

arguments
    pptxFile string
    nSlides double = NaN
    outDir string = ""
end
[~, info] = slc.readPptxNotes(pptxFile);
md = fullfile(asl.privateTmp(), "pptx_notes.md");          % ノートの本文を含むので、同期されない非公開のフォルダに
c = onCleanup(@() deleteIfExists(md));
fid = fopen(md, "w", "n", "UTF-8");
if fid < 0, error("asl:readPptx", "書き込めません: %s", md); end
fprintf(fid, "%s\n", info.script);
fclose(fid);
if isnan(nSlides), nSlides = sum(startsWith(info.script, "# slide ")); end
[S, T] = asl.readScript(md, nSlides, outDir);
end

function deleteIfExists(f)
if isfile(f), delete(f); end
end
