classdef LivePlugin < asl.Plugin
    % LIVEPLUGIN  MATLAB のコードで描き、発表中の出来事に応える利用者のプラグインの土台 ("type": "matlab")
    %
    %   plugins/<id>/plugin.json: {"id": "…", "type": "matlab", "directives": ["livepoll"], "matlab": "<クラス名>"}
    %   plugins/<id>/<クラス名>.m: classdef … < asl.LivePlugin
    %     img  = render(obj, item, k, cfg)      … 書き出すとき: このスライドの @ 行 1 つの最初の絵 (figure か PNG のパス。[] なら無し)。
    %                                             ブラウザ版・PWA ではこの絵がそのまま出る (応答は MATLAB で動かすときだけ)
    %     onEvent(obj, ev, api)                 … 発表中: ev.name = "start" / "slide" / "step" / "answer" (クイズ) / "click" / "end"、
    %                                             ev.slide, ev.step, ev.data, ev.items (このスライドのこのプラグインの @ 行)
    %   api (asl.LiveApi): show(key, 図か PNG, at=[x y w h])、clear(key)、say(text)、act(actions)、goto(slide, step)
    %   実行するのは利用者のプラグインのフォルダ (asl.userPluginsDir) にあるものだけ。資料 (.aslpres) の中のコードは実行しない。
    %   初めて使うとき (コードが変わったときも) アプリで確認を出し、許可したものだけ動かす (asl.pluginApproval)。

    methods
        function obj = LivePlugin(varargin)
            obj@asl.Plugin(varargin{:});
        end

        function item = build(~, kind, pos, args, ~)
            item = args;
            item.directive = string(kind);
            if ~isempty(pos), item.pos = pos; end
        end

        function img = render(~, item, k, cfg) %#ok<INUSD>
            img = [];
        end

        function onEvent(~, ev, api) %#ok<INUSD>
        end

        function [items, nSteps, msgs] = export(obj, items, k, cfg, ctx)
            % render の絵を media/live/ に保存し、項目に image (相対パス) と plugin (id) を付ける (ページは組み込みの live が描く)
            nSteps = 0; msgs = strings(0, 1);
            for i = 1:numel(items)
                it = items{i};
                it.plugin = obj.Id;
                if ~isfield(it, "key"), it.key = obj.Id + "-" + i; end
                it.key = string(it.key);
                it.key = regexprep(it.key, '[^\w\-]', "_");          % ファイル名に使う
                try
                    img = obj.render(it, k, cfg);
                    if ~isempty(img)
                        ld = fullfile(ctx.viewerDir, "media", "live");
                        if ~isfolder(ld), mkdir(ld); end
                        name = obj.Id + "-" + k + "-" + it.key + ".png";
                        asl.LiveApi.savePng(img, fullfile(ld, name));
                        it.image = "media/live/" + name;
                    end
                catch err
                    msgs(end+1) = sprintf("スライド %d: プラグイン %s の render がエラーになりました: %s", k, obj.Id, err.message); %#ok<AGROW>
                end
                asl.LiveApi.closeFigureOf(img);
                items{i} = it;
            end
        end
    end
end
