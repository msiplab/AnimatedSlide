classdef DrawTool < handle
    % DRAWTOOL  キャラクターを描くパッド (uifigure + uihtml の web/draw.html)
    %
    %   D = asl.DrawTool()                        % 新しいキャラクターを描く
    %   D = asl.DrawTool(Character="neko")        % 既にあるキャラクターを開いて直す
    %   D = asl.DrawTool(OnSaved=@(folder, c) ...) % 保存したら呼ばれる
    %
    %   部品 (からだ・あたま・目・口・まゆ・うで・おまけ) を 600×800 の共通キャンバスに描く。
    %   ペン・消しゴム・塗りつぶし・戻す、下絵のガイド、ほかの部品を薄く重ねる、画像の取り込み (白を透明に)。
    %   右に「できあがり」(web/asl-char.js で表情・動作・口パクを確かめる)。
    %   ［保存］で asl.writeCharacter が <保存先>/<id>/parts/*.png と character.json を書く。
    %   保存先の既定は asl.userCharactersDir (同期されないフォルダ)。

    properties (SetAccess = private)
        Fig = []
        Html = []
        Folder string = ""        % 保存先 (キャラクターごとのフォルダの親)
        Editing string = ""       % 開いているキャラクターのフォルダ
        LastSaved string = ""
        Staged string = ""        % ページの一時コピー (?v= 付き。uihtml のキャッシュ対策)
    end
    properties
        OnSaved = []              % @(folder, c)
    end

    methods
        function obj = DrawTool(opts)
            arguments
                opts.Character string = ""
                opts.SaveDir string = asl.userCharactersDir()
                opts.OnSaved = []
                opts.Position double = []
            end
            obj.Folder = opts.SaveDir;
            obj.OnSaved = opts.OnSaved;
            if strlength(opts.Character) > 0
                [~, obj.Editing] = asl.loadCharacter(opts.Character);
            end
            pos = opts.Position;
            if isempty(pos)
                mp = get(groot, "MonitorPositions"); r = mp(1, :);
                w = min(1240, r(3) - 40); h = min(820, r(4) - 100);
                pos = [r(1) + 20, r(2) + 60, w, h];
            end
            obj.Fig = uifigure(Name=asl.tr("キャラクターを描く — AnimatedSlide"), Position=pos, ...
                Icon=asl.logoFile(), CloseRequestFcn=@(~, ~) obj.close());
            g = uigridlayout(obj.Fig, [1 1], Padding=0);
            obj.Html = uihtml(g, HTMLSource=obj.stagePage(), HTMLEventReceivedFcn=@(~, e) obj.onHtml(e));
        end

        function close(obj)
            if ~isempty(obj.Fig) && isvalid(obj.Fig), delete(obj.Fig); end
            obj.Fig = []; obj.Html = [];
            if strlength(obj.Staged) > 0 && isfolder(obj.Staged)
                try, rmdir(obj.Staged, "s"); catch, end %#ok<CTCH>
                obj.Staged = "";
            end
        end

        function page = stagePage(obj)
            % web/draw.html と draw.css / draw.js / asl-char.js を、時刻を名前にした一時フォルダにそのまま写す
            % (uihtml の Chromium は .js/.css をキャッシュするので、直しても古いままになることがある。フォルダが
            % 毎回変わるので URL も変わり、キャッシュに当たらない)。exportViewer のように ?v= を付けたり、
            % ファイル名に時刻を入れたりすると exportapp が "Export unsuccessful" になったので、名前は変えない
            webDir = fullfile(asl.appRoot(), "web");
            obj.Staged = fullfile(tempdir, "asl-draw-" + string(datetime("now", Format="yyyyMMddHHmmssSSS")));
            mkdir(obj.Staged);
            for nm = ["draw.html", "draw.css", "draw.js", "asl-char.js"]
                copyfile(fullfile(webDir, nm), fullfile(obj.Staged, nm));
                fileattrib(fullfile(obj.Staged, nm), "+w");   % 閉じるときに消せるように (ツールボックスのファイルは読み取り専用のことがある)
            end
            page = fullfile(obj.Staged, "draw.html");
        end

        function delete(obj)
            obj.close();
        end

        function tf = isOpen(obj)
            tf = ~isempty(obj.Fig) && isvalid(obj.Fig);
        end
    end

    methods (Access = private)
        function onHtml(obj, e)
            name = string(e.HTMLEventName);
            d = e.HTMLEventData;
            try
                switch name
                    case "ready"
                        % ロゴは data URL で渡す (uihtml は web/ の外 ../resources/ を読めなかった)
                        if isfile(asl.logoFile())
                            sendEventToHTMLSource(obj.Html, "logo", struct(url=asl.DrawTool.dataUrl(asl.logoFile())));
                        end
                        if strlength(obj.Editing) > 0, obj.sendPackage(obj.Editing); end
                    case "save"
                        [folder, c] = asl.writeCharacter(d, obj.Folder);
                        obj.LastSaved = folder;
                        sendEventToHTMLSource(obj.Html, "saved", struct(folder=folder));
                        if ~isempty(obj.OnSaved), obj.OnSaved(folder, c); end
                    case "jserror"
                        warning("asl:drawTool", "ページの JavaScript エラー: %s (行 %d)", string(d.message), d.line);
                    case "importImage"
                        [f, p] = uigetfile({"*.png;*.jpg;*.jpeg;*.bmp;*.gif", "画像"}, "部品にする画像");
                        figure(obj.Fig);
                        if isequal(f, 0)
                            sendEventToHTMLSource(obj.Html, "image", struct(dataUrl=""));
                            return
                        end
                        sendEventToHTMLSource(obj.Html, "image", struct(key=string(d.key), dataUrl=asl.DrawTool.dataUrl(fullfile(p, f))));
                end
            catch err
                if ~isempty(obj.Html) && isvalid(obj.Html)
                    sendEventToHTMLSource(obj.Html, "error", struct(message=err.message));
                end
                warning("asl:drawTool", "%s", err.message);
            end
        end

        function sendPackage(obj, folder)
            % 既にあるキャラクターの部品を data URL にしてページに送る
            c = jsondecode(asl.readText(fullfile(folder, "character.json")));
            parts = struct();
            for layer = string(fieldnames(c.parts))'
                p = c.parts.(layer);
                if ischar(p) || isstring(p)
                    parts.(layer) = asl.DrawTool.dataUrl(fullfile(folder, string(p)));
                elseif isstruct(p)
                    for v = string(fieldnames(p))'
                        if strlength(string(p.(v))) > 0
                            parts.(layer + "_" + v) = asl.DrawTool.dataUrl(fullfile(folder, string(p.(v))));
                        end
                    end
                end
            end
            % ページは "layer/variant" で受けるので、_ を / に直したキーで送る (jsonencode は任意の文字列をキーにできないため
            % 配列で送る)
            keys = string(fieldnames(parts))';
            list = cell(numel(keys), 1);
            for i = 1:numel(keys)
                k = keys(i);
                kk = regexprep(k, '^(eyes|mouth|brows|armL|armR|extra)_', '$1/');
                list{i} = struct(key=kk, url=parts.(k));
            end
            sendEventToHTMLSource(obj.Html, "load", struct(pkg=c, list={list}));
        end
    end

    methods (Static)
        function u = dataUrl(file)
            [~, ~, ext] = fileparts(file);
            mime = "image/png";
            switch lower(ext)
                case {".jpg", ".jpeg"}, mime = "image/jpeg";
                case ".gif", mime = "image/gif";
                case ".bmp", mime = "image/bmp";
            end
            fid = fopen(file, "r");
            if fid < 0, error("asl:drawTool", "読めません: %s", file); end
            b = fread(fid, "*uint8"); fclose(fid);
            u = "data:" + mime + ";base64," + string(matlab.net.base64encode(b));
        end
    end
end
