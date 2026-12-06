function [S, T] = readScript(src, nSlides, outDir)
% READSCRIPT  台本を読む: @ 行 (キャラクター・グラフの指示) と、VoicedSlide のセリフ table
%
%   [S, T] = asl.readScript("lecture_script.md", nSlides, outDir)
%
%   S : slc.readScript のセリフ table (slide, text, textEn, rate, padBefore, padAfter)
%   T : asl.readDirectives の @ 行の table
%   @ 行を抜いた台本は <outDir>/script_filtered.md に書く (outDir が "" なら一時フォルダ)。

arguments
    src string
    nSlides double = NaN
    outDir string = ""
end
if strlength(outDir) > 0
    out = fullfile(outDir, "script_filtered.md");
else
    out = "";
end
[T, filtered] = asl.readDirectives(src, out);
S = slc.readScript(filtered, nSlides);
end
