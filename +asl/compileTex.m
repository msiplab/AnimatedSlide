function pdf = compileTex(texFile, latexmk)
% COMPILETEX  beamer の tex を組版して PDF にする (aslnarration.sty / s2vnarration.sty を使えるようにする)
%
%   pdf = asl.compileTex("docs/tutorial/animatedslide-tutorial.tex")
%
%   AnimatedSlide の latex フォルダを TeX の検索先に加えてから slc.compileTex を呼ぶ
%   (slc.compileTex が SlideCore の latex フォルダも足すので、両方の .sty が使える)。
%   LuaLaTeX で組版する (tex のフォルダに latexmkrc があればその設定に従う)。

arguments
    texFile string
    latexmk string = "latexmk"
end
styDir = fullfile(asl.appRoot(), "latex");
old = getenv("TEXINPUTS");
setenv("TEXINPUTS", replace(styDir, "\", "/") + "//" + pathsep + old);
c = onCleanup(@() setenv("TEXINPUTS", old));
pdf = slc.compileTex(texFile, latexmk);
end
