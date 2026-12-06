classdef Presenter < handle
    % PRESENTER  発表窓 (uihtml のビューワー) を開き、スライド・段階の状態とイベントを扱う
    %
    %   P = asl.Presenter(viewerDir, cfg)               % <outDir>/viewer を開く
    %   P = asl.Presenter(viewerDir, cfg, Fullscreen=false, Monitor=1, OnEvent=@(name, data) ...)
    %   P.goto(3, 0); P.next(); P.prev(); P.fullscreen(true); P.close()
    %
    %   ページ側 (web/viewer.js) がキーとクリックを受けて状態を変え、"key"/"state"/"pointer"/"hotkey" を送ってくる。
    %   MATLAB 側からは sendEventToHTMLSource で "goto"/"pointer"/"act"/"say"/"mic"/"chart" を送る。
    %   イベントは asl.EventLog (cfg.recordSession なら <viewerDir>/../session_<時刻>.jsonl) に残す。

    properties (SetAccess = private)
        Fig = []                  % 発表窓 (uifigure)
        Html = []                 % uihtml
        Cfg                       % 設定
        Dir string = ""           % viewer フォルダ
        Timeline = []             % timeline.json の内容
        Slide double = 1
        Step double = 0
        Ready logical = false     % ページが timeline を読み終えたか
        Started logical = false   % 利用者が最初の操作をしたか (音の再生はこれ以降)
        Log = []                  % asl.EventLog
        LastPointer = [NaN NaN]   % 直近のクリックの位置 (ページ比率)
        Pending = {}              % Ready になる前に頼まれた送信
        Live = []                 % asl.LiveHub (許可された MATLAB のコードのプラグインに出来事を配る)
    end
    properties
        OnEvent = []              % @(name, data) …。ページからのイベントを受け取る (アプリ・エージェント用)
    end

    methods
        function obj = Presenter(viewerDir, cfg, opts)
            arguments
                viewerDir string
                cfg struct
                opts.Fullscreen logical = true
                opts.Monitor double = NaN
                opts.OnEvent = []
                opts.Open logical = true
            end
            obj.Dir = slc.toAbs(viewerDir);
            obj.Cfg = cfg;
            obj.OnEvent = opts.OnEvent;
            tlFile = fullfile(obj.Dir, "timeline.json");
            if ~isfile(tlFile), error("asl:noTimeline", "timeline.json がありません: %s (先に書き出してください)", tlFile); end
            obj.Timeline = jsondecode(asl.readText(tlFile));
            logFile = "";
            if isfield(cfg, "recordSession") && cfg.recordSession
                logFile = fullfile(fileparts(obj.Dir), "session_" + string(datetime("now", Format="yyyyMMdd-HHmmss")) + ".jsonl");
            end
            obj.Log = asl.EventLog(logFile);
            obj.refreshLive();
            if opts.Open, obj.open(Fullscreen=opts.Fullscreen, Monitor=opts.Monitor); end
        end

        function open(obj, opts)
            arguments
                obj
                opts.Fullscreen logical = true
                opts.Monitor double = NaN
            end
            if obj.isOpen(), figure(obj.Fig); return; end
            mon = opts.Monitor;
            if isnan(mon), mon = obj.Cfg.viewerMonitor; end
            mp = get(groot, "MonitorPositions");
            mon = max(1, min(size(mp, 1), round(mon)));
            r = mp(mon, :);
            w = round(r(3) * 0.8); h = round(w * 9 / 16);
            pos = [r(1) + round((r(3) - w) / 2), r(2) + round((r(4) - h) / 2), w, h];
            obj.Fig = uifigure(Name=obj.windowTitle(), Position=pos, Color=[0 0 0], Visible="off", ...
                Icon=asl.logoFile(), AutoResizeChildren="off", ...
                CloseRequestFcn=@(~, ~) obj.close(), KeyPressFcn=@(~, e) obj.onFigKey(e));
            g = uigridlayout(obj.Fig, [1 1], Padding=0, BackgroundColor=[0 0 0]);
            obj.Html = uihtml(g, HTMLSource=fullfile(obj.Dir, "index.html"), ...
                HTMLEventReceivedFcn=@(~, e) obj.onHtml(e), DataChangedFcn=@(~, e) obj.onData(e));
            obj.Fig.Visible = "on";
            if opts.Fullscreen, obj.fullscreen(true); end
            obj.Log.add("open", struct(viewer=obj.Dir, monitor=mon, fullscreen=opts.Fullscreen));
        end

        function reload(obj)
            % 書き出し直した viewer を読み直す (ページのスクリプトも新しくするため、窓を開き直す)
            if ~obj.isOpen(), return; end
            fs = obj.Fig.WindowState == "fullscreen";
            k = obj.Slide; s = obj.Step;
            obj.Timeline = jsondecode(asl.readText(fullfile(obj.Dir, "timeline.json")));
            obj.close();
            obj.Slide = min(k, obj.nSlides()); obj.Step = s;
            obj.refreshLive();
            obj.open(Fullscreen=fs);
        end

        function refreshLive(obj)
            % MATLAB のコードのプラグインを読み直す (許可を変えた・取り込んだ・書き出し直した後。アプリが呼ぶ)
            if isempty(obj.Live), obj.Live = asl.LiveHub(obj); else, obj.Live.refresh(); end
            for m = obj.Live.Messages', warning("asl:livePlugin", "%s", m); end
        end

        function s = windowTitle(obj)
            % 発表窓の題名。画面の言語か発表の言語 (timeline の config.pageLang) が English なら英語 (0.17.0)
            lang = "ja";
            try
                if isfield(obj.Timeline, "config") && isfield(obj.Timeline.config, "pageLang"), lang = string(obj.Timeline.config.pageLang); end
            catch
            end
            if lang == "en" || slc.uiLang() == "en", s = "AnimatedSlide Presentation"; else, s = "AnimatedSlide プレゼン"; end
        end

        function tf = isOpen(obj)
            tf = ~isempty(obj.Fig) && isvalid(obj.Fig);
        end

        function close(obj)
            if obj.isOpen() && ~isempty(obj.Live), obj.Live.dispatch("end"); end
            if obj.isOpen()
                obj.Log.add("close", struct(slide=obj.Slide, step=obj.Step));
                delete(obj.Fig);
            end
            obj.Fig = []; obj.Html = []; obj.Ready = false;
        end

        function delete(obj)
            obj.close();
        end

        function fullscreen(obj, on)
            if ~obj.isOpen(), return; end
            if on, obj.Fig.WindowState = "fullscreen"; else, obj.Fig.WindowState = "normal"; end
        end

        % ----- 操作 (MATLAB 側から) -----
        function goto(obj, k, step)
            arguments
                obj
                k double
                step double = 0
            end
            obj.send("goto", struct(slide=k, step=step));
        end

        function next(obj)
            sl = obj.slideInfo(obj.Slide);
            if obj.Step < sl.nSteps, obj.goto(obj.Slide, obj.Step + 1);
            elseif obj.Slide < obj.nSlides(), obj.goto(obj.Slide + 1, 0);
            end
        end

        function prev(obj)
            if obj.Step > 0, obj.goto(obj.Slide, obj.Step - 1);
            elseif obj.Slide > 1, obj.goto(obj.Slide - 1, obj.slideInfo(obj.Slide - 1).nSteps);
            end
        end

        function pointer(obj, x, y)
            % ポインタを (x, y) (ページ比率) に出す。NaN で消す
            if isnan(x), obj.send("hidePointer", struct()); else, obj.send("pointer", struct(x=x, y=y, kind="xy")); end
        end

        function black(obj, on)
            obj.send("black", struct(on=logical(on)));
        end

        function focus(obj)
            % 発表窓を前に出し、ページにキーの焦点を渡す
            if ~obj.isOpen(), return; end
            figure(obj.Fig);
            obj.send("focus", struct());
        end

        function start(obj)
            % 「クリックして始めます」の案内を閉じて始める (録画や自動進行で、クリックの代わりに)
            obj.send("start", struct());
        end

        function simKey(obj, key, shift)
            % テスト用: ページの中でキーを押したことにする ("ArrowRight", " ", "f" など)
            arguments
                obj
                key string
                shift logical = false
            end
            obj.send("simKey", struct(key=key, shift=shift));
        end

        function act(obj, actions)
            % エージェントの動作 (構造体のセル配列) をまとめて送る
            if isempty(actions), return; end
            obj.send("act", struct(actions={actions}));
        end

        function say(obj, data)
            obj.send("say", data);
        end

        function send(obj, name, data)
            % ページにイベントを送る (Ready 前は貯めて、Ready になったら送る)
            if ~obj.isOpen(), return; end
            if ~obj.Ready && name ~= "ping"
                obj.Pending{end+1} = {name, data}; return
            end
            sendEventToHTMLSource(obj.Html, name, data);
        end

        function n = nSlides(obj)
            n = numel(obj.Timeline.slides);
        end

        function sl = slideInfo(obj, k)
            sl = obj.Timeline.slides(k);
            if iscell(sl), sl = sl{1}; end
        end
    end

    methods (Hidden)
        function d = onCourse(obj, d)
            % plugins/course の頼み: 記録の読み書き (asl.learningDir)・コピー・提出先を開く・控えの PDF を保存。返すのは名前だけの d
            what = string(d.name);
            x = struct();
            if isfield(d, "data") && isstruct(d.data), x = d.data; end
            d = struct(id="course", name=what);
            switch what
                case "load"
                    f = recordFile(x.key);
                    v = "";
                    if isfile(f), v = string(fileread(f, Encoding="UTF-8")); end
                    obj.send("plugin", struct(id="course", name="loaded", data=struct(key=string(x.key), value=v)));
                case "save"
                    f = recordFile(x.key);
                    fid = fopen(f, "w", "n", "UTF-8");
                    if fid < 0, warning("asl:learning", "学習の記録を書けません: %s", f); return; end
                    fwrite(fid, unicode2native(char(string(x.value)), "UTF-8"));
                    fclose(fid);
                    if ~ispc, system(sprintf('chmod 600 "%s"', f)); end
                case "copy"
                    clipboard("copy", char(string(x.text)));
                case "open"
                    u = string(x.url);
                    if startsWith(u, "https://"), web(u, "-browser"); end
                case "finish"                            % 学生が［終了する］: 少し待って窓を閉じる (この呼び出しの中で消さない)
                    t = timer(StartDelay=0.3, TimerFcn=@(tm, ~) closeLater(obj, tm));
                    start(t);
                case "savePdf"
                    [fn, p] = uiputfile("*.pdf", asl.tr("修了証の控えを保存"), char(fullfile(string(getenv(homeVar())), string(x.name))));
                    figure(obj.Fig);
                    if isequal(fn, 0), return; end
                    fid = fopen(fullfile(p, fn), "w");
                    fwrite(fid, matlab.net.base64decode(char(string(x.data))));
                    fclose(fid);
                    obj.send("plugin", struct(id="course", name="saved", data=struct(ok=true)));
            end
        end
    end

    methods (Access = private)
        function onHtml(obj, e)
            name = string(e.HTMLEventName);
            d = e.HTMLEventData;
            if ~isstruct(d), d = struct(); end
            switch name
                case "ready"
                    obj.Ready = true;
                    for p = obj.Pending, sendEventToHTMLSource(obj.Html, p{1}{1}, p{1}{2}); end
                    obj.Pending = {};
                    obj.goto(obj.Slide, obj.Step);
                    obj.send("focus", struct());
                case "started"
                    obj.Started = true;
                    obj.Live.dispatch("start");
                case {"key", "state"}
                    k0 = obj.Slide; s0 = obj.Step;
                    if isfield(d, "slide"), obj.Slide = d.slide; end
                    if isfield(d, "step"), obj.Step = d.step; end
                    if name == "state" && obj.Slide ~= k0, obj.Live.dispatch("slide");
                    elseif name == "state" && obj.Step ~= s0, obj.Live.dispatch("step"); end
                    if name == "key", obj.Log.add("goto", struct(slide=obj.Slide, step=obj.Step)); end
                case "hotkey"
                    key = string(d.key);
                    switch key
                        case "fullscreen", obj.fullscreen(obj.Fig.WindowState ~= "fullscreen");
                        case "escape",     obj.fullscreen(false);
                    end
                    obj.Log.add("hotkey", struct(key=key));
                case "pointer"
                    if isfield(d, "x"), obj.LastPointer = [d.x d.y]; end
                    obj.Log.add("pointer", struct(x=obj.LastPointer(1), y=obj.LastPointer(2), slide=obj.Slide, step=obj.Step));
                    obj.Live.dispatch("click", struct(x=obj.LastPointer(1), y=obj.LastPointer(2)));
                case "error"
                    warning("asl:viewer", "ビューワーのエラー: %s", jsonencode(d));
                case "pong"
                    % 往復の確認用。記録しない
                otherwise
                    if name == "plugin" && isfield(d, "id") && string(d.id) == "course" && isfield(d, "name")
                        d = obj.onCourse(d);                     % 学習の記録・修了証 (中身はログにもアプリにも渡さない)
                    end
                    obj.Log.add(name, d);
                    if name == "plugin" && isfield(d, "id") && string(d.id) == "quiz" && isfield(d, "name") && string(d.name) == "answer"
                        obj.Live.dispatch("answer", d.data);   % クイズの答え (MATLAB のコードのプラグインが集計に使える)
                    end
            end
            if ~isempty(obj.OnEvent)
                try
                    obj.OnEvent(name, d);
                catch err
                    warning("asl:onEvent", "%s", err.message);
                end
            end
        end

        function onData(obj, e)
            d = e.Data;
            if isstruct(d) && isfield(d, "slide"), obj.Slide = d.slide; obj.Step = d.step; end
        end

        function onFigKey(obj, e)
            % uihtml に焦点がないときだけここに来る (ふつうはページ側が受ける)
            switch string(e.Key)
                case {"rightarrow", "space", "pagedown"}, obj.next();
                case {"leftarrow", "pageup"},             obj.prev();
                case "f",      obj.fullscreen(obj.Fig.WindowState ~= "fullscreen");
                case "escape", obj.fullscreen(false);
            end
        end
    end
end

function f = recordFile(key)
% 記録の鍵 (asl-learning/<科目>/<在籍番号>) → asl.learningDir の中のファイル
k = regexprep(string(key), "[^\w.-]", "_");
f = fullfile(asl.learningDir(), k + ".json");
end

function closeLater(obj, tm)
stop(tm); delete(tm);
if isvalid(obj), obj.close(); end
end

function v = homeVar()
if ispc, v = "USERPROFILE"; else, v = "HOME"; end
end
