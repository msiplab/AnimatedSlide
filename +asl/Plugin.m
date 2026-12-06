classdef Plugin < handle
    % PLUGIN  AnimatedSlide のプラグインの土台 (組み込みの plugins/<id>/ のクラスはこれを継ぐ)
    %
    %   プラグイン = 1 つのフォルダ plugins/<id>/:
    %     plugin.json … id・版・受け持つ @ 行の語 (directives)・層 (layer)・MATLAB のクラス (matlab)・ページの JS / CSS (page)
    %     <クラス>.m  … このクラスを継いだもの (任意。無ければ asl.Plugin のまま = args をそのままページに渡す)
    %     page.js     … ページ側。ASL.plugins.register("<id>", factory) で登録する
    %   流れ: asl.readDirectives が @ 行を見つける → asl.buildSteps が build でスライドに集める (steps(k).fx.<id>)
    %   → asl.exportViewer が export でデータと段階を決め、timeline の slides[k].fx.<id> に書く → page.js が描く。
    %   作る・探すのは asl.plugins (一覧) と asl.pluginFor (@ 行の語 → プラグイン。factory)。
    %   コードを含むプラグインは AnimatedSlide が配る組み込みだけ (PWA で他人の資料のコードを走らせない)。

    properties (SetAccess = protected)
        Id string = ""          % plugin.json の id (timeline の fx のフィールド名)
        Manifest struct = struct()
        Dir string = ""         % plugins/<id>
    end

    methods
        function obj = Plugin(manifest, dir)
            if nargin > 0
                obj.Manifest = manifest;
                obj.Id = string(manifest.id);
                obj.Dir = string(dir);
            end
        end

        function item = build(~, kind, pos, args, k) %#ok<INUSD>
            % @ 行 1 つをスライド k の項目にする (既定: 名前=値の args。位置の語があれば pos も)
            item = args;
            if ~isempty(pos), item.pos = pos; end
        end

        function [items, nSteps, msgs] = export(~, items, k, cfg, ctx) %#ok<INUSD>
            % 書き出しのとき: スライド k の項目 (セル) のデータを用意し、要る段階の数を返す (既定: そのまま、0)
            % ctx = struct(viewerDir, mediaDir, srcDirs, nSlides, nSteps): 素材のコピー先 (mediaDir = <viewer>/media/<id>)、
            %       ファイルを探すフォルダ、スライドの枚数、本体 (印と @cue) で決まったこのスライドの段階の数
            nSteps = 0;
            msgs = strings(0, 1);
        end

        function [conf, msgs] = exportConfig(~, cfg, ctx) %#ok<INUSD>
            % 書き出しのとき (資料全体で 1 回): timeline の config に足す・上書きする値 (例: 設定のファイルをコピーした先)
            conf = struct();
            msgs = strings(0, 1);
        end

        function cb = layout(~, cb, k, items, cfg) %#ok<INUSD>
            % スライド k をどこに描くか (舞台の画素 [x y w h]) を変える (既定: そのまま。背景の余白 margin など)
            % ポインタ・キャラクター・グラフも、この cb を基準に置かれる
        end
    end
end
