classdef LiveApi < handle
    % LIVEAPI  MATLAB のコードのプラグイン (asl.LivePlugin) が発表窓に返すための口 (onEvent の api)
    %
    %   api.show(key, img)                      … 絵を出す・差し替える。img = figure / PNG のパス / 画像の配列
    %   api.show(key, img, At=[x y w h])        … 場所 (スライドの割合)。省略すると、その @ 行の at= か右上
    %   api.clear(key)                          … 消す
    %   api.say(text) / api.say(text, "both")   … キャラクターの吹き出し (声は合成済みのものだけ。既定は吹き出しだけ)
    %   api.act(actions)                        … 表情・動作 (asl.Presenter.act と同じ)
    %   api.goto(slide, step)                   … スライドを動かす
    %   絵は <viewer>/media/live/ の PNG に書き、ページの組み込みのプラグイン live に送る。

    properties (SetAccess = private)
        Presenter                 % asl.Presenter (または send / say / act / goto を持つもの。テスト用)
        Dir string = ""           % viewer のフォルダ
        Count double = 0
    end

    methods
        function obj = LiveApi(presenter, viewerDir)
            obj.Presenter = presenter;
            obj.Dir = string(viewerDir);
        end

        function show(obj, key, img, opts)
            arguments
                obj
                key string
                img
                opts.At double = []
            end
            ld = fullfile(obj.Dir, "media", "live");
            if ~isfolder(ld), mkdir(ld); end
            obj.Count = obj.Count + 1;
            name = "live-" + regexprep(key, '[^\w\-]', "_") + "-" + obj.Count + ".png";   % 名前を変えて、ページのキャッシュを避ける
            asl.LiveApi.savePng(img, fullfile(ld, name));
            d = struct(op='show', key=char(key), src=char("media/live/" + name), slide=obj.Presenter.Slide);   % string は 1 要素の配列として届くので char で。slide = 描いたときの枚 (ページは今の枚と違えば捨てる)
            if ~isempty(opts.At), d.at = opts.At; end
            obj.Presenter.send("live", d);
        end

        function clear(obj, key)
            obj.Presenter.send("live", struct(op='clear', key=char(key)));
        end

        function say(obj, text, mode)
            if nargin < 3, mode = "bubble"; end
            obj.Presenter.say(struct(text=string(text), mode=string(mode)));
        end

        function act(obj, actions)
            obj.Presenter.act(actions);
        end

        function goto(obj, slide, step)
            if nargin < 3, step = 0; end
            obj.Presenter.goto(slide, step);
        end
    end

    methods (Static)
        function closeFigureOf(img)
            % render が返した figure (か axes の親) を閉じる (数値・パスなら何もしない)
            if isnumeric(img) || islogical(img) || isstring(img) || ischar(img) || isempty(img), return; end
            try
                if isscalar(img) && isgraphics(img), f = ancestor(img, "figure"); if ~isempty(f), close(f); end, end
            catch
            end
        end

        function savePng(img, file)
            % figure / axes → exportgraphics、PNG のパス → コピー、配列 → imwrite
            if isnumeric(img) || islogical(img)              % 先に見る (isgraphics は数値の配列でも要素ごとに答えるので)
                imwrite(img, file);
            elseif isstring(img) || ischar(img)
                copyfile(img, file);
            elseif isscalar(img) && isgraphics(img)
                exportgraphics(img, file, Resolution=150);
            else
                error("asl:liveImage", "絵の形が分かりません (figure / PNG のパス / 画像の配列)");
            end
        end
    end
end
