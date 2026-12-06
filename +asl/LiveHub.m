classdef LiveHub < handle
    % LIVEHUB  発表中の出来事を、許可された MATLAB のコードのプラグイン (asl.LivePlugin) に配る (asl.Presenter が持つ)
    %
    %   H = asl.LiveHub(presenter)               % 許可されたものだけ (asl.pluginApproval)。無ければ何もしない
    %   H.dispatch("slide", struct())            % ev.name = start / slide / step / answer / click / end
    %   H.refresh()                              % 許可を変えた・取り込んだ後に作り直す (asl.Presenter.refreshLive)
    %   配るたびに許可を確かめ直す (取り消したらその場で止まる)。プラグインのエラーは発表を止めず、警告にして、次の出来事も配る。

    properties (SetAccess = private)
        Plugins = {}              % asl.LivePlugin
        Api                       % asl.LiveApi
        Presenter
        Messages string = strings(0, 1)
    end

    methods
        function obj = LiveHub(presenter)
            obj.Presenter = presenter;
            obj.Api = asl.LiveApi(presenter, presenter.Dir);
            obj.refresh();
        end

        function refresh(obj)
            obj.Plugins = {}; obj.Messages = strings(0, 1);
            for p = asl.plugins()'
                if p.builtin || p.type ~= "matlab", continue; end
                if ~asl.pluginApproval(p.id)
                    obj.Messages(end+1) = sprintf("プラグイン %s は MATLAB のコードを含みます。許可されていないので動かしません (アプリで確認)", p.id);
                    continue
                end
                try
                    o = asl.pluginFor(p.id);
                catch err
                    obj.Messages(end+1) = sprintf("プラグイン %s を作れませんでした: %s", p.id, err.message); continue
                end
                if isa(o, "asl.LivePlugin"), obj.Plugins{end+1} = o; end
            end
        end

        function dispatch(obj, name, data)
            if nargin < 3, data = struct(); end
            if isempty(obj.Plugins), return; end
            k = obj.Presenter.Slide; st = obj.Presenter.Step;
            for i = 1:numel(obj.Plugins)
                o = obj.Plugins{i};
                if ~asl.pluginApproval(o.Id), continue; end          % 取り消されたら配らない
                ev = struct(name=string(name), slide=k, step=st, data=data, items={obj.items(o.Id, k)});
                try
                    o.onEvent(ev, obj.Api);
                catch err
                    warning("asl:livePlugin", "プラグイン %s (%s): %s", o.Id, name, err.message);
                end
            end
        end
    end

    methods (Access = private)
        function it = items(obj, id, k)
            % このスライドの、このプラグインの @ 行 (timeline の slides[k].fx.live の plugin = id のもの)
            it = {};
            tl = obj.Presenter.Timeline;
            if isempty(tl) || ~isfield(tl, "slides"), return; end
            sl = tl.slides; if ~iscell(sl), sl = num2cell(sl); end
            if k < 1 || k > numel(sl) || ~isfield(sl{k}, "fx") || ~isfield(sl{k}.fx, "live"), return; end
            L = sl{k}.fx.live; if ~iscell(L), L = num2cell(L); end
            it = L(cellfun(@(x) isfield(x, "plugin") && string(x.plugin) == id, L));
        end
    end
end
