function d = learningDir()
% LEARNINGDIR  学習の記録 (plugins/course。在籍番号ごとのクイズの答え) を置くフォルダ (この PC の中だけ。同期されない場所)
%
%   d = asl.learningDir()
%   Windows: %LOCALAPPDATA%\asl\learning、ほか: ~/.local/share/asl/learning。環境変数 ASL_LEARNING_DIR があればそこ (テスト用)
%   ブラウザ・PWA では、同じ記録をブラウザの localStorage に置く (MATLAB の発表窓の uihtml は終わると消えるので、ここに書く)。

e = string(getenv("ASL_LEARNING_DIR"));
if strlength(e) > 0
    d = e;
elseif ispc
    d = fullfile(string(getenv("LOCALAPPDATA")), "asl", "learning");
else
    d = fullfile(string(getenv("HOME")), ".local", "share", "asl", "learning");
end
if ~isfolder(d)
    mkdir(d);
    if ~ispc, system(sprintf('chmod 700 "%s"', d)); end      % ほかの人に見せない
end
end
