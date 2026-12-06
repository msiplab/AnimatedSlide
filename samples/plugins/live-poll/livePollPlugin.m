classdef livePollPlugin < asl.LivePlugin
    % LIVEPOLLPLUGIN  MATLAB のコードのプラグインの見本: クイズの答えを数えて、棒グラフを描き直す
    %
    %   台本:  @quiz id=q1 q="PSNR の単位は？" choices="dB|%|秒" answer=1 at=0.04,0.18,0.48
    %          @livepoll on=q1 labels="dB|%|秒" at=0.56,0.18,0.40,0.55 title="みんなの答え"
    %          @char msip left scale=0.3                … キャラクターは左に (右に置くと棒グラフに重なる)
    %   書き出すとき (render): 0 の棒グラフ (ブラウザ版・PWA ではこれが出る)
    %   発表中 (onEvent): クイズの答え ("answer") を数え、そのたびに描き直して api.show で差し替える。"start" で数え直す

    properties
        Counts = dictionary(string.empty, {})    % クイズの id → 選んだ番号ごとの数
    end

    methods
        function obj = livePollPlugin(varargin)
            obj@asl.LivePlugin(varargin{:});
        end

        function img = render(obj, item, ~, ~)
            img = obj.draw(item, zeros(1, numel(labels(item))));
        end

        function onEvent(obj, ev, api)
            switch ev.name
                case "start"
                    obj.Counts = dictionary(string.empty, {});
                case "answer"
                    q = string(ev.data.quiz);
                    for i = 1:numel(ev.items)                % このスライドの @livepoll のうち、そのクイズを見ているもの
                        it = ev.items{i};
                        if string(it.on) ~= q || ev.data.choice < 1, continue; end
                        n = zeros(1, numel(labels(it)));
                        if isKey(obj.Counts, q), n = obj.Counts{q}; end
                        n(ev.data.choice) = n(ev.data.choice) + 1;
                        obj.Counts{q} = n;
                        f = obj.draw(it, n);
                        api.show(string(it.key), f);
                        close(f);
                    end
            end
        end
    end

    methods (Access = private)
        function f = draw(~, item, n)
            f = figure(Visible="off", Color="w", Position=[100 100 640 480]);
            b = bar(categorical(labels(item), labels(item)), n, FaceColor=[0.13 0.44 0.69]);
            b.Labels = string(n);
            ylim([0 max(3, max(n) + 1)]);
            title(string(getf(item, "title", "みんなの答え")), FontSize=16);
            set(gca, FontSize=14, Box="off");
        end
    end
end

function L = labels(item)
L = strtrim(split(string(getf(item, "labels", "1|2|3")), "|"))';
end

function v = getf(s, name, default)
if isfield(s, name), v = s.(name); else, v = default; end
end
