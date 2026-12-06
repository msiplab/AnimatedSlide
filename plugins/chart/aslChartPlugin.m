classdef aslChartPlugin < asl.Plugin
    % ASLCHARTPLUGIN  グラフ (@chart) のプラグイン。データは asl.chartSpec が読み (CSV・MATLAB の関数・パラメータ)、
    % 系列を段階で出すぶんの段階を足す。ページ側は plugins/chart/page.js。

    methods
        function obj = aslChartPlugin(varargin)
            obj@asl.Plugin(varargin{:});
        end

        function item = build(~, ~, ~, args, ~)
            item = args;                                  % データと段階は export で決める
        end

        function [items, nSteps, msgs] = export(~, items, k, cfg, ~)
            msgs = strings(0, 1);
            nSteps = 0;
            specs = {};
            for i = 1:numel(items)
                [c, m] = asl.chartSpec(items{i}, k, cfg);
                msgs = [msgs; m(:)]; %#ok<AGROW>
                if isempty(c), continue; end
                specs{end+1} = c; %#ok<AGROW>
                if c.nBuild > 0, nSteps = max(nSteps, c.from + c.nBuild - 1); end
            end
            items = specs;
        end
    end
end
