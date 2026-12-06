classdef AnimatedSlideApp < handle
    % ANIMATEDSLIDEAPP  スライドと台本から、キャラクターの動くライブ発表ビューワーを作って開くアプリ
    %
    %   app = AnimatedSlideApp;
    %   app = AnimatedSlideApp("slides.pdf");
    %
    %   1. ［選ぶ…］でスライドを選ぶ (出力先と台本の既定パスも決まる)
    %   2. 台本 (<pdf>_script.md) にセリフと @ 行 (キャラクター・グラフの指示) を書く
    %   3. ［② 書き出し］でビューワーの素材 (<pdf>_out/viewer) を作る
    %   4. ［▶ プレゼンを始める］で発表窓を開く。→ / Space で段階とスライドを送る
    %
    %   処理本体は +asl (共通の部品 SlideCore は +slc)。VoicedSlideApp の画面の作りを写している。

    properties (SetAccess = private)   % 外から見える (スクリプト・テストから使う)
        Presenter = []            % 発表窓 (asl.Presenter)
        Companion = []            % 相棒 (asl.Companion。chat と音声認識)
    end

    properties (Access = private)
        Cfg                       % 設定 (asl.defaultConfig)
        S                         % セリフ table (slc.readScript)
        T                         % 台本の @ 行 (asl.readDirectives)
        Imgs = strings(0, 1)      % スライド画像のパス
        Timeline = []             % 直近の asl.exportViewer の結果
        Sel = 1                   % 選択中のスライド
        Env = []                  % 使える機能 (vs.checkEnvironment)
        Ready = false             % 起動が終わったか (ログの描画に使う)
        ScriptSource = "file"     % セリフの元: "file" (.md) / "tex" (PDF に埋め込み。表示だけ) / "pptx" (PowerPoint のノート。表示だけ)
        DrawTools = {}            % お絵かきパッド (asl.DrawTool)
        Mic = []                  % マイク (asl.MicListener)
        Ticker = []               % 背景の仕事を取り込む timer (10 Hz)
        Dirty = false             % 台本に未保存の変更があるか
        Exported = false          % 今の台本で書き出してあるか
        Busy = false              % 処理中 (runStep の間)
        Cover = []                % 起動中の板 (slc.startCover。画面を作り終えたら消す)
        SavedCfg = ""             % 最後に開いた・保存したプロジェクトの設定 (jsonencode。終了のとき、変わっていれば保存するか聞く。0.33.0)
    end

    properties (Access = private)   % UI
        Fig
        PdfLabel
        ScriptLabel
        OutLabel
        SlideTable
        Axes
        TextArea
        TextLabel                 % セリフの欄の見出し (音声の言語で日本語 / English)
        SlideLabel
        DirLabel                  % 選択中のスライドの @ 行 (台本 .md なら編集できる。0.33.0)
        DirCaption                % その見出し
        ClickLabel
        Btn = struct()            % 状態で有効・無効を切り替えるボタン (updateEnables)
        ChatLog                   % 相棒との会話
        ChatInput
        ChatStatus
        ChatModel
        MicLevel                  % マイクの入力の大きさ
        MicLabel
        MicDrop                   % 相棒のタブのマイクの選択 (設定タブの［マイク］と同じ cfg.micName)
        Log
        SettingFields = struct()
        PluginList = []           % 「プラグイン」のタブの一覧 (uilistbox)
        DictTable = []            % 「読み替え辞書」のタブの表 (uitable。from・to・lang。変えるとすぐ辞書のファイルに書く)
        DictLabel = []            % 使っている辞書のファイル
        CharPosDrop = []          % サブの位置 (右 / 左 / 中央 / 位置を指定) と x・y
        CharPosX = []
        MainPosDrop = []          % メインの位置 (同じ形)
        MainPosX = []
        MainPosY = []
        StageAx = []              % 登場する人のタブの舞台 (asl.stagePreview。0.25.0)
        StageImg = []
        StageLabels = {}
        StageLayout = []
        StageThumbs = []          % id → struct(rgb, alpha, c) (containers.Map。姿の絵の使い回し)
        Drag = []                 % 舞台でドラッグ中の役 (struct(role, dx, dy, name))
        RoleThumb = struct()      % 役のカードの絵 (uiimage)
        PortraitOpts = struct(seed=0, steps=40, glasses="photo", extra="")   % 似顔絵 (生成) の作る前の窓で選んだ値 (起動中は覚える。0.27.0)
        CharPosY = []
        LangDrop = []             % 画面の言語 (ヘッダー)
        Tabs
        Steps = gobjects(0)       % 工程バー
        NextHint
        StatusLabel
    end

    methods
        function app = AnimatedSlideApp(pdfFile, opts)
            arguments
                pdfFile string = ""
                opts.Project string = ""           % 開き直すとき (restartApp) の仮のプロジェクト
                opts.Position double = []         % 窓の位置 (開き直すとき)
                opts.SavedCfg string = ""          % 開き直す前の「保存したプロジェクト」(終了のときの確認を引き継ぐ)
            end
            aslSetup(Quiet=true);
            slc.uiLang(getpref("VoicedSlide", "uiLang", "ja"));   % 画面の言語 (VoicedSlide と共通の設定。MATLAB を通して 1 つ)
            app.Cfg = asl.defaultConfig();
            app.S = slc.emptyScript(0);
            app.T = emptyDirectives();
            app.buildUi();
            if ~isempty(opts.Position), app.Fig.Position = opts.Position; end
            app.refreshAll();
            app.checkEnv();
            if strlength(opts.Project) > 0                   % 開き直し: 仮のプロジェクトから状態を戻す
                app.Cfg = asl.loadProject(opts.Project);
                if strlength(app.Cfg.pdfFile) > 0 && isfile(app.Cfg.pdfFile), app.setPdf(app.Cfg.pdfFile); else, app.refreshAll(); end
                app.SavedCfg = opts.SavedCfg;
            elseif endsWith(lower(pdfFile), ".tex")            % AnimatedSlideApp("x.tex") … 組版して開く
                app.Cfg.texFile = slc.toAbs(pdfFile);
                app.runStep(@app.doCompile);
            elseif endsWith(lower(pdfFile), ".pptx")           % AnimatedSlideApp("x.pptx") … PDF に書き出して開く
                app.Cfg.pptxFile = slc.toAbs(pdfFile);
                app.runStep(@app.doPptx);
            elseif endsWith(lower(pdfFile), ".aslpres")    % 配布用のコンテンツファイル … 発表窓をそのまま開く
                app.log(tr("配布用のファイルを開きます: ") + pdfFile);
                app.Presenter = asl.openPackage(pdfFile);
                app.updateEnables();
            elseif strlength(pdfFile) > 0
                app.setPdf(slc.toAbs(pdfFile));
            else
                app.log(tr("PDF (または beamer の TeX・PowerPoint の pptx) を選んでください。"));
            end
            slc.endCover(app.Cover); app.Cover = [];       % 作っておいた画面を見せ、起動中の板を消す
            app.prepareButtons(app.Fig);                   % 押した直後の「お待ちください…」と二度押しの防ぎ
            app.Ready = true;
            scroll(app.Log, "bottom");
        end

        function delete(app)
            app.stopCompanion();
            for i = 1:numel(app.DrawTools), try, delete(app.DrawTools{i}); catch, end, end
            if ~isempty(app.Presenter) && isvalid(app.Presenter), delete(app.Presenter); end
            if isvalid(app.Fig), delete(app.Fig); end
        end
    end

    %% ===== UI の構築 =====
    methods (Access = private)
        function buildUi(app)
            app.Fig = uifigure(Name="AnimatedSlide " + asl.version(), Position=[80 60 1280 820], ...
                Icon=asl.logoFile(), CloseRequestFcn=@(~, ~) app.onClose());
            theme(app.Fig, app.Cfg.theme);
            app.Fig.ThemeChangedFcn = @(~, ~) app.applyTheme();
            app.Cover = slc.startCover(app.Fig, App="AnimatedSlide", Logo=asl.logoFile());   % 部品を作る間 (50 秒ほどの PC がある) に出す
            g = uigridlayout(app.Fig, [4 1], RowHeight={"fit", 46, "1x", 174}, Padding=[12 10 12 10], RowSpacing=8, Visible="off");

            app.buildHeader(g);
            app.buildSteps(g);

            mid = uigridlayout(g, [1 2], ColumnWidth={300, "1x"}, Padding=0, ColumnSpacing=10);
            app.SlideTable = uitable(mid, ColumnName={"No", tr("段階"), tr("セリフ")}, ...
                ColumnWidth={36, 44, "auto"}, RowName={}, SelectionType="row", ...
                Multiselect="off", SelectionChangedFcn=@(~, e) app.onSelectSlide(e));
            app.Tabs = uitabgroup(mid, SelectionChangedFcn=@(~, e) app.ensureTab(e.NewValue));
            app.buildSlideTab(uitab(app.Tabs, Title=tr("スライド")));
            % ほかのタブの中身は初めて開いたときに作る (ensureTab。起動が 44 秒 → 短く)
            uitab(app.Tabs, Title=tr("登場する人"), UserData=@app.buildCharacterTab);
            uitab(app.Tabs, Title=tr("相棒 (chat)"), UserData=@app.buildChatTab);
            uitab(app.Tabs, Title=tr("読み替え辞書"), UserData=@app.buildDictTab);
            uitab(app.Tabs, Title=tr("プラグイン"), UserData=@app.buildPluginTab);
            uitab(app.Tabs, Title=tr("設定"), UserData=@app.buildSettingsTab);

            bot = uigridlayout(g, [1 2], ColumnWidth={190, "1x"}, Padding=0, ColumnSpacing=10);
            btns = uigridlayout(bot, [7 1], RowSpacing=5, Padding=0);
            app.Btn.images = uibutton(btns, Text=tr("① 画像化"), ButtonPushedFcn=@(~, ~) app.runStep(@app.doImages), ...
                Tooltip=tr("PDF の各ページを画像にします"));
            app.Btn.export = uibutton(btns, Text=tr("② 書き出し"), ButtonPushedFcn=@(~, ~) app.runStep(@app.doExport), ...
                Tooltip=tr("台本からビューワーの素材 (viewer フォルダ) を作ります"));
            app.Btn.present = uibutton(btns, Text=tr("▶ プレゼンを始める"), FontWeight="bold", FontSize=13, Tag="primaryFill", ...
                Tooltip=tr("発表窓を開きます (書き出していなければ先に書き出します)"), ButtonPushedFcn=@(~, ~) app.runStep(@app.doPresent));
            app.Btn.closePresent = uibutton(btns, Text=tr("■ 発表窓を閉じる"), ButtonPushedFcn=@(~, ~) app.closePresenter());
            app.Btn.distribute = uibutton(btns, Text=tr("📦 配布用に書き出し"), ButtonPushedFcn=@(~, ~) app.runStep(@app.doDistribute), ...
                Tooltip=tr("MATLAB なしで開ける形にします: .aslpres (専用ビューワー / PWA 用)、ブラウザで開くフォルダ、1 ファイルの HTML (どれを作るかは設定の「記録と配布」)"));
            app.Btn.record = uibutton(btns, Text=tr("🎬 発表を録画する"), ButtonPushedFcn=@(~, ~) app.onRecord(), ...
                Tooltip=tr("キャラクターが全部読む代理モードで最後まで自動で上演し、画面を録って MP4 にします (設定は変えません。題名・大きさ・fps・上限は設定の「記録と配布」)"));
            app.Btn.voicedSlide = uibutton(btns, Text=tr("🎞 VoicedSlide 用に書き出す"), ButtonPushedFcn=@(~, ~) app.runStep(@app.doVoicedSlide), ...
                Tooltip=tr("キャラクター・グラフの指示を除いた PDF・台本・辞書・設定を 1 つのフォルダにまとめます。VoicedSlide の［プロジェクトを開く…］で開くと、そのまま動画を作れます"));
            app.Log = uitextarea(bot, Editable="off", FontName="Consolas", FontSize=11);
            app.applyTheme();
        end

        function prepareButtons(~, parent)
            % 処理を走らせるボタンは二度押しで重ねて走らないように止め、すべてのボタンに押した直後の知らせを付ける
            % (起動の終わりに窓全体、初めて開いたタブはそのタブで。slc.guardButtons は包んだボタンを包み直さない)
            for h = findall(parent, Type="uibutton")'
                fn = h.ButtonPushedFcn;
                if isa(fn, "function_handle") && (contains(func2str(fn), "runStep") || contains(func2str(fn), "gotoStep"))
                    h.Interruptible = "off"; h.BusyAction = "cancel";
                end
            end
            slc.guardButtons(parent, ExcludeFcn="onClose");   % ［終了］は窓を消すので包まない
        end

        function ensureTab(app, tab)
            % 中身をまだ作っていないタブ (UserData に作る関数) を、初めて開いたときに作る
            if isempty(tab) || ~isvalid(tab) || ~isa(tab.UserData, "function_handle"), return; end
            build = tab.UserData; tab.UserData = [];
            wait = uilabel(tab, Text="⏳ " + tr("準備しています…"), Position=[20 tab.InnerPosition(4) - 50 400 30], FontSize=14);
            drawnow;
            build(tab);
            delete(wait);
            app.applyTheme();
            app.refreshSettingFields();                   % 作った欄に今の設定を入れる
            app.refreshCharPos(); app.refreshStage();
            if ~isempty(app.MicDrop) && isvalid(app.MicDrop), app.fillMics(app.MicDrop); end
            app.updateEnables();
            app.prepareButtons(tab);
        end

        function buildHeader(app, g)
            hd = uigridlayout(g, [2 1], RowHeight={30, 58}, Padding=0, RowSpacing=8);
            % 1 行目は VoicedSlide と同じ並び: ロゴ (左端)・題名・版と一言 / 画面の言語・開き直す・プロジェクト
            top = uigridlayout(hd, [1 9], ColumnWidth={30, "fit", "1x", "fit", "fit", "fit", "fit", "fit", "fit"}, Padding=0, ColumnSpacing=8);
            uiimage(top, ImageSource=asl.logoFile(), ScaleMethod="fit", Tooltip=tr("MSIP Lab (新潟大学)"), Tag="logo");
            uilabel(top, Text="AnimatedSlide", FontSize=18, FontWeight="bold", Tag="primary");
            app.StatusLabel = uilabel(top, Text=asl.version() + tr("  ・  スライドの横でキャラクターが動き、話し、答えます"), Tag="muted", FontSize=11);
            app.LangDrop = uidropdown(top, Items=["🌐 日本語", "🌐 English"], ItemsData=["ja", "en"], Value=slc.uiLang(), ...
                Tooltip=tr("画面の言語 (選んだら［↻ 開き直す］)"), ValueChangedFcn=@(~, e) app.onUiLang(e.Value));
            app.Btn.restart = uibutton(top, Text=tr("↻ 開き直す"), Tooltip=tr("選んだ言語でアプリを開き直します (開いている PDF・設定はそのまま)"), ...
                ButtonPushedFcn=@(~, ~) app.restartApp());
            uibutton(top, Text=tr("プロジェクトを開く…"), ButtonPushedFcn=@(~, ~) app.onOpenProject());
            uibutton(top, Text=tr("プロジェクトを保存"), ButtonPushedFcn=@(~, ~) app.onSaveProject());
            uibutton(top, Text=tr("？ 聞く"), ButtonPushedFcn=@(~, ~) app.onAskHelp(), ...
                Tooltip=tr("操作の質問に、マニュアルをもとに AI が答えます (PC の中の Ollama か ChatGPT・Claude)"));
            uibutton(top, Text=tr("終了"), ButtonPushedFcn=@(~, ~) app.onClose(), ...   % 窓の × と同じ
                Tooltip=tr("AnimatedSlide を閉じます (保存していない台本があれば、保存するか聞きます)"));
            cards = uigridlayout(hd, [1 3], Padding=0, ColumnSpacing=10);
            app.PdfLabel    = app.card(cards, tr("スライド (PDF / TeX / pptx)"), tr("選ぶ…"), @app.onChoosePdf);
            app.ScriptLabel = app.card(cards, tr("台本 (.md / TeX / pptx)"), tr("開く…"), @app.onLoadScript);
            app.OutLabel    = app.card(cards, tr("出力先"), tr("変更…"), @app.onChooseOut);
        end

        function lbl = card(app, parent, caption, btnText, fcn)
            [~, gg] = app.panel(parent, "", 2, 2);
            gg.RowHeight = {"fit", "fit"}; gg.ColumnWidth = {"1x", "fit"};
            uilabel(gg, Text=caption, FontSize=11, Tag="muted");
            uibutton(gg, Text=btnText, ButtonPushedFcn=@(~, ~) fcn());
            lbl = uilabel(gg, Text=tr("(未選択)"), FontWeight="bold");
            lbl.Layout.Row = 2; lbl.Layout.Column = [1 2];
        end

        function buildSteps(app, g)
            names = tr(["① スライド", "② 台本", "③ キャラクター", "④ 書き出し", "⑤ プレゼン"]);
            sg = uigridlayout(g, [1 numel(names) + 1], ColumnWidth=[repmat({"1x"}, 1, numel(names)), {"2x"}], Padding=0, ColumnSpacing=6);
            app.Steps = gobjects(1, numel(names));
            for i = 1:numel(names)
                app.Steps(i) = uibutton(sg, Text=names(i), Tag="step", ButtonPushedFcn=@(~, ~) app.gotoStep(i));
            end
            app.NextHint = uilabel(sg, Text="", Tag="hint", FontSize=12);
        end

        function gotoStep(app, k)
            switch k
                case 1, app.Tabs.SelectedTab = app.Tabs.Children(1); if isempty(app.Cfg.pdfFile) || strlength(app.Cfg.pdfFile) == 0, app.onChoosePdf(); end
                case 2, app.Tabs.SelectedTab = app.Tabs.Children(1); if strlength(app.Cfg.scriptFile) == 0, app.onLoadScript(); end
                case 3, app.Tabs.SelectedTab = app.Tabs.Children(2); app.ensureTab(app.Tabs.Children(2));
                case 4, app.runStep(@app.doExport);
                case 5, app.runStep(@app.doPresent);
            end
        end

        function refreshSteps(app)
            done = [strlength(app.Cfg.pdfFile) > 0 && isfile(app.Cfg.pdfFile), ...
                    height(app.S) > 0 && any(strlength(app.S.(app.narrVar())) > 0), ...
                    true, app.Exported, ~isempty(app.Presenter) && isvalid(app.Presenter) && app.Presenter.isOpen()];
            cur = find(~done, 1); if isempty(cur), cur = numel(done); end
            th = app.theme();
            for i = 1:numel(app.Steps)
                b = app.Steps(i);
                if done(i) && i ~= cur
                    b.BackgroundColor = th.okFill; b.FontColor = th.okText; b.FontWeight = "normal";
                elseif i == cur
                    b.BackgroundColor = th.fill; b.FontColor = th.onPrimary; b.FontWeight = "bold";
                else
                    b.BackgroundColor = app.cardColor(); b.FontColor = th.muted; b.FontWeight = "normal";
                end
            end
            hints = [tr("PDF を選んでください"), tr("台本 (.md) を開くか、セリフを書いてください"), tr("キャラクターを選んでください (任意)"), ...
                     tr("［② 書き出し］でビューワーの素材を作ります"), tr("［▶ プレゼンを始める］で発表窓を開きます")];
            app.NextHint.Text = tr("次は: ") + hints(cur);
        end

        function buildSlideTab(app, tab)
            g = uigridlayout(tab, [1 2], ColumnWidth={"1x", 380}, Padding=8, ColumnSpacing=8);
            left = uigridlayout(g, [3 1], RowHeight={24, "1x", 22}, Padding=0, RowSpacing=4);
            nav = uigridlayout(left, [1 3], ColumnWidth={60, "1x", 60}, Padding=0);
            uibutton(nav, Text="◀", ButtonPushedFcn=@(~, ~) app.select(app.Sel - 1));
            app.SlideLabel = uilabel(nav, Text="", HorizontalAlignment="center", FontWeight="bold");
            uibutton(nav, Text="▶", ButtonPushedFcn=@(~, ~) app.select(app.Sel + 1));
            app.Axes = uiaxes(left); axis(app.Axes, "off"); app.Axes.Toolbar.Visible = "off"; disableDefaultInteractivity(app.Axes);
            app.ClickLabel = uilabel(left, Text=tr("画像をクリックすると [*x,y] をクリップボードにコピーします"), Tag="muted", FontSize=11);
            right = uigridlayout(g, [5 1], RowHeight={20, "1x", 20, 90, "fit"}, Padding=0, RowSpacing=4);
            app.TextLabel = uilabel(right, Text=tr("セリフ (日本語。[*語] が段階になります)"), Tag="muted", FontSize=11);
            app.TextArea = uitextarea(right, ValueChangedFcn=@(~, ~) app.commitText());
            app.DirCaption = uilabel(right, Text=tr("このスライドの @ 行 (キャラクター・グラフの指示。1 行に 1 つ)"), Tag="muted", FontSize=11);
            app.DirLabel = uitextarea(right, FontName="Consolas", FontSize=11, ValueChangedFcn=@(~, ~) app.commitDirectives(), ...
                Tooltip=tr("@char・@say・@cue・@chart などを 1 行に 1 つ。@rate・@padBefore・@padAfter も書けます。欄の外をクリックすると反映します"));
            bb = uigridlayout(right, [2 3], Padding=0, ColumnSpacing=6, RowSpacing=4, RowHeight={24, 24});
            app.Btn.saveScript = uibutton(bb, Text=tr("台本を保存"), ButtonPushedFcn=@(~, ~) app.onSaveScript(), ...
                Tooltip=tr("セリフと @ 行を台本 (.md) に書きます"));
            app.Btn.saveScriptAs = uibutton(bb, Text=tr("名前を付けて保存…"), ButtonPushedFcn=@(~, ~) app.onSaveScriptAs(), ...
                Tooltip=tr("別の名前の台本 (.md) に書き、これからはその台本を使います"));
            app.Btn.reload = uibutton(bb, Text=tr("台本を読み直す"), ButtonPushedFcn=@(~, ~) app.onReloadScript(), ...
                Tooltip=tr("台本のファイルを読み直します (アプリでの保存していない変更は捨てます)"));
            app.Btn.toScript = uibutton(bb, Text=tr("📝 台本で編集する…"), ButtonPushedFcn=@(~, ~) app.onToScript(), ...
                Tooltip=tr("TeX・PowerPoint に書いたセリフと @ 行を台本 (.md) に書き出し、これからはアプリで編集します (設定の［セリフの元］で TeX・pptx に戻せます)"));
            app.Btn.recompile = uibutton(bb, Text=tr("再組版"), ButtonPushedFcn=@(~, ~) app.runStep(@app.doCompile), ...
                Tooltip=tr("TeX を組版し直して (pptx は PDF に書き出し直して)、スライドを作り直します。セリフの元が TeX・pptx なら、セリフと @ 行も読み直します"));
        end

        function buildCharacterTab(app, tab)
            % 登場する人 (0.24.0。役の設定をわかりやすく): 役はメイン (プレゼンター = スライドのセリフを読む人) と
            % サブ (アシスタント = @say・質問・相棒の返事を言う人)。役ごとに 姿 (出さない / マスコット / 似顔絵 (線画) / 似顔絵 (生成)) と
            % 声を独立に選ぶ。姿を出さなくても声だけ割り当てられる。声の中身 (エンジン・名前・話速) は設定タブの「声 (音声合成)」。
            % 0.25.0 (割り当てをグラフィカルに): 上に舞台 (発表画面の縮図。姿をドラッグで動かす)、役ごとのカード (姿の絵・姿・声・［▶ 声を試す］)
            g = uigridlayout(tab, [13 2], RowHeight={200, 162, "fit", "fit", "fit", "fit", "fit", "fit", "fit", "fit", 64, "fit", "1x"}, ...
                ColumnWidth={230, "1x"}, Padding=12, RowSpacing=6, Scrollable="on");
            sec = @(t) uilabel(g, Text=t, FontWeight="bold", Tag="section");
            posItems = tr(["右", "左", "中央", "右の外 (黒帯)", "左の外 (黒帯)", "位置を指定 (x, y)"]); posData = ["right", "left", "center", "outright", "outleft", "xy"];
            posTip = tr("右の外・左の外は、4:3 のスライドを 16:9 の画面で映すときの黒帯に置きます (本文に重ならない。黒帯が無ければ右・左)。舞台の絵をドラッグしても動かせます。台本の @char で枚ごとに変えられます");
            % --- 舞台 ---
            app.StageAx = uiaxes(g, XTick=[], YTick=[], Box="off", Color=[0.1 0.1 0.11]);
            app.StageAx.Layout.Row = 1; app.StageAx.Layout.Column = [1 2];
            app.StageAx.Toolbar.Visible = "off"; disableDefaultInteractivity(app.StageAx);
            app.StageAx.XAxis.Visible = "off"; app.StageAx.YAxis.Visible = "off";
            app.StageThumbs = containers.Map();
            % --- 役のカード (メイン / サブ) ---
            cards = uigridlayout(g, [1 2], Padding=0, ColumnSpacing=10, RowHeight={162});
            cards.Layout.Row = 2; cards.Layout.Column = [1 2];
            app.buildRoleCard(cards, "main", tr("メイン (プレゼンター): スライドのセリフを読む人"), ...
                tr("メインの姿。出さなくても、声だけを割り当てられます。読み上げ (吹き込み・音声合成) のとき口が動きます"), ...
                tr(["自分で話す (声は流さず、キーで送る)", "吹き込み (VoicedSlide で録った自分の声を流して自動で進む)", "音声合成 (設定の「声 (音声合成)」のメインの声で読み、自動で進む)"]), ["live", "takes", "synth"], "live", ...
                tr("吹き込みの無いスライドは、メインの声の音声合成で代読します。読み終えたら次へ進む・字幕などは設定タブの「読み上げ」"));
            app.buildRoleCard(cards, "buddy", tr("サブ (アシスタント): @say・質問・相棒の返事を言う人"), ...
                tr("サブの姿。出さなくても、声だけを割り当てられます (@say の声が流れ、吹き出しの代わりに字幕に出ます)"), ...
                tr(["音声合成 (設定の「声 (音声合成)」のサブの声。空ならメインと同じ)", "出さない (吹き出しだけ。質問もしない)"]), ["synth", "none"], "synth", ...
                tr("メインとサブで違う声にすると自然です (例: メイン = M001、サブ = Mei)"));
            % --- 位置と大きさ (役ごと) ---
            uilabel(g, Text=tr("メインの位置 (足元)"));
            [app.MainPosDrop, app.MainPosX, app.MainPosY] = app.posRow(g, posItems, posData, "outleft", 0.12, 0.97, posTip, @() app.onCharPos("main"));
            uilabel(g, Text=tr("メインの大きさ (画面の高さに対する比率)"));
            app.SettingFields.mainScale = uieditfield(g, "numeric", Value=0.5, Limits=[0.15 1.2], ValueChangedFcn=@(~, e) app.onSetting("mainScale", e.Value));
            uilabel(g, Text=tr("メインの姿を出すスライド"));
            app.SettingFields.mainAppear = uidropdown(g, Items=tr(["いつも", "台本に @char main のあるスライドだけ (ほかは声だけ)"]), ItemsData=["always", "char"], Value="always", ...
                ValueChangedFcn=@(~, e) app.onSetting("mainAppear", string(e.Value)), Tooltip=tr("一部のスライドでだけメインの姿を見せたいときに。台本のそのスライドに @char main と書きます (TeX では \aslchar{main})"));
            uilabel(g, Text=tr("サブの位置 (足元)"));
            [app.CharPosDrop, app.CharPosX, app.CharPosY] = app.posRow(g, posItems, posData, "outright", 0.88, 0.97, posTip, @() app.onCharPos("buddy"));
            uilabel(g, Text=tr("サブの大きさ (画面の高さに対する比率)"));
            app.SettingFields.charScale = uieditfield(g, "numeric", Value=0.5, Limits=[0.15 1.2], ValueChangedFcn=@(~, e) app.onSetting("charScale", e.Value));
            % --- 共通 ---
            h = sec(tr("共通")); h.Layout.Column = [1 2];
            uilabel(g, Text=tr("背景"));
            app.SettingFields.charBackdrop = uidropdown(g, Items=tr(["明るい楕円を置く", "置かない"]), ItemsData=["on", "off"], Value="on", ...
                Tooltip=tr("キャラクターの後ろに、縁をぼかした明るい楕円を置きます (黒帯や暗いスライドの上でも見やすく)"), ...
                ValueChangedFcn=@(~, e) app.onSetting("charBackdrop", string(e.Value)));
            uilabel(g, Text=tr("性格 (サブの質問・相棒の口調。空ならキャラクターの性格)"), WordWrap="on");
            app.SettingFields.charPersonality = uitextarea(g, Value="", ValueChangedFcn=@(~, e) app.onSetting("charPersonality", string(strjoin(string(e.Value), " "))));
            bb = uigridlayout(g, [1 5], Padding=0, ColumnSpacing=6);
            bb.Layout.Row = 12; bb.Layout.Column = [1 2];
            app.Btn.draw = uibutton(bb, Text=tr("✏️ 新しく描く…"), ButtonPushedFcn=@(~, ~) app.onDraw(""), ...
                Tooltip=tr("お絵かきパッドで自分のマスコットを描きます (からだ・あたま・目・口・うで を部品ごとに)"));
            app.Btn.edit = uibutton(bb, Text=tr("選んでいる姿を直す…"), ButtonPushedFcn=@(~, ~) app.onDraw(asl.roleChar(app.Cfg)), ...
                Tooltip=tr("サブ (無ければメイン) の姿をパッドで開いて描き直します (保存すると別名でも保存できます)"));
            app.Btn.portrait = uibutton(bb, Text=tr("📷 写真から似顔絵 (線画)…"), ButtonPushedFcn=@(~, ~) app.onMakePortrait("lineart"), ...
                Tooltip=tr("顔写真から線画の似顔絵を作り、メインの姿にします (この PC の中だけで。写真は外に送らず、保存もしません)。正面を向いて顔が大きく写った写真が向いています"));
            app.Btn.anime = uibutton(bb, Text=tr("🎨 写真から似顔絵 (生成)…"), ButtonPushedFcn=@(~, ~) app.onMakePortrait("anime"), ...
                Tooltip=tr("顔写真からアニメ風の似顔絵を作り、メインの姿にします (画像を編集する拡散モデル Qwen-Image-Edit。この PC の NVIDIA の GPU で約 15 分。写真は外に送りません。本人の顔に限ります)"));
            uibutton(bb, Text=tr("一覧を更新"), ButtonPushedFcn=@(~, ~) app.refreshCharacters());
            note = uilabel(g, Text=tr("舞台の絵は発表画面の縮図です。姿をドラッグすると位置が変わります (スライドの外の黒帯に置くと「右の外」「左の外」)。ナレーション (吹き込み・音声合成) ではメインの口が動き、@say・質問・相棒の返事ではサブの口が動きます。台本の @char / @expr / @say は サブに効き、@char main … のように書けばメインに効きます。描いた姿は ") + asl.userCharactersDir() + tr(" に保存されます。"), ...
                WordWrap="on", Tag="muted");
            note.Layout.Row = 13; note.Layout.Column = [1 2];
            app.refreshCharacters();
        end

        function buildRoleCard(app, parent, role, title, figTip, voiceItems, voiceData, voiceDefault, voiceTip)
            % 役のカード: 姿の絵 + 姿・声のドロップダウン + ［▶ 声を試す］(+ サブは［学生の代わりに質問する］)
            card = uipanel(parent, BorderType="none", Tag="card");
            rows = 4; if role == "buddy", rows = 5; end
            cg = uigridlayout(card, [rows 3], RowHeight=[{22}, repmat({24}, 1, rows - 1)], ColumnWidth={78, 36, "1x"}, Padding=8, RowSpacing=4, ColumnSpacing=6, Tag="card");
            t = uilabel(cg, Text=title, FontWeight="bold", Tag="section"); t.Layout.Row = 1; t.Layout.Column = [1 3];
            im = uiimage(cg, ScaleMethod="fit"); im.Layout.Row = [2 rows]; im.Layout.Column = 1;
            app.RoleThumb.(role) = im;
            if role == "main", charName = "mainChar"; voiceName = "mainVoice"; else, charName = "buddyChar"; voiceName = "buddyVoice"; end
            % 絵が列 1 の行 2〜 にまたがるので、残りは行と列を明示する (自動の配置は絵の次の空きから始まり、行がずれた)
            l = uilabel(cg, Text=tr("姿")); l.Layout.Row = 2; l.Layout.Column = 2;
            app.SettingFields.(charName) = uidropdown(cg, Items=tr("(出さない)"), ItemsData="", Value="", ValueChangedFcn=@(~, e) app.onSetting(charName, string(e.Value)), Tooltip=figTip);
            app.SettingFields.(charName).Layout.Row = 2; app.SettingFields.(charName).Layout.Column = 3;
            l = uilabel(cg, Text=tr("声")); l.Layout.Row = 3; l.Layout.Column = 2;
            vg = uigridlayout(cg, [1 2], ColumnWidth={"1x", "fit"}, Padding=0, ColumnSpacing=6); vg.Layout.Row = 3; vg.Layout.Column = 3;
            app.SettingFields.(voiceName) = uidropdown(vg, Items=voiceItems, ItemsData=voiceData, Value=voiceDefault, ValueChangedFcn=@(~, e) app.onSetting(voiceName, string(e.Value)), Tooltip=voiceTip);
            app.Btn.("voice_" + role) = uibutton(vg, Text=tr("▶ 声を試す"), ButtonPushedFcn=@(~, ~) app.onTestVoice(role), ...
                Tooltip=tr("この役の今の声で短い文を読みます (設定タブの「声 (音声合成)」の設定。合成に数秒かかります)"));
            if role == "buddy"
                l = uilabel(cg, Text=tr("質問")); l.Layout.Row = 4; l.Layout.Column = 2;
                qg = uigridlayout(cg, [1 3], ColumnWidth={"fit", "fit", 64}, Padding=0, ColumnSpacing=6); qg.Layout.Row = 4; qg.Layout.Column = 3;
                app.SettingFields.buddyAsks = uicheckbox(qg, Text=tr("学生の代わりに質問する"), Value=false, ValueChangedFcn=@(~, e) app.onSetting("buddyAsks", logical(e.Value)), ...
                    Tooltip=tr("メインが自分で話すとき、数枚ごとに手を上げて質問します。Ollama があればスライドの内容からサブの性格で質問を作り、無ければ定型文です。質問の声は書き出しのときに合成します"));
                uilabel(qg, Text=tr("何枚ごと"), HorizontalAlignment="right");
                app.SettingFields.studentEvery = uieditfield(qg, "numeric", Value=2, Limits=[1 50], RoundFractionalValues="on", ValueChangedFcn=@(~, e) app.onSetting("studentEvery", e.Value));
            end
        end

        function refreshStage(app)
            % 舞台 (asl.stagePreview) と役のカードの絵を今の設定で描き直す
            if isempty(app.StageAx) || ~isvalid(app.StageAx), return; end
            slide = "";
            if ~isempty(app.Imgs) && isfile(app.Imgs(1)), slide = app.Imgs(1); end
            try
                [img, L] = asl.stagePreview(app.Cfg, SlideImage=slide, Thumbs=app.StageThumbs);
            catch err
                app.log(tr("舞台を描けませんでした: ") + err.message); return
            end
            app.StageLayout = L;
            if isempty(app.StageImg) || ~isvalid(app.StageImg)
                app.StageImg = image(app.StageAx, img, ButtonDownFcn=@(~, ~) app.onStageDown());
                app.StageAx.XLim = [0.5 size(img, 2) + 0.5]; app.StageAx.YLim = [0.5 size(img, 1) + 0.5]; app.StageAx.YDir = "reverse";
                app.StageAx.DataAspectRatio = [1 1 1];
            else
                app.StageImg.CData = img;
            end
            for k = 1:numel(app.StageLabels), if isvalid(app.StageLabels{k}), delete(app.StageLabels{k}); end, end
            app.StageLabels = {};
            for role = ["main", "buddy"]
                r = L.(role);
                if ~r.present, continue; end
                lab = roleLabel(role);
                if r.voiceOnly                                   % 声だけ (姿なし): 上の隅に札だけ (0.33.0。前は灰色の人影で、姿を出さない設定が効いていないように見えた)
                    x = (r.box(1) + r.box(3)) / 2; y = (r.box(2) + r.box(4)) / 2;
                    app.StageLabels{end+1} = text(app.StageAx, x, y, "🔊 " + lab + tr(" (声だけ・姿なし)"), Color=[1 1 1], FontSize=10, HorizontalAlignment="center", ...
                        BackgroundColor=[0.3 0.3 0.33], Margin=2, PickableParts="none");
                    continue
                end
                x = (r.box(1) + r.box(3)) / 2; y = min(size(img, 1) - 8, r.box(4) + 10);
                app.StageLabels{end+1} = text(app.StageAx, x, y, lab, Color=[1 1 1], FontSize=10, HorizontalAlignment="center", BackgroundColor=[0 0.53 0.33], Margin=2, PickableParts="none");
            end
            % カードの絵 (姿、無ければシルエット)
            for role = ["main", "buddy"]
                if ~isfield(app.RoleThumb, role) || ~isvalid(app.RoleThumb.(role)), continue; end
                if role == "main", id = string(app.Cfg.mainChar); else, id = string(app.Cfg.buddyChar); end
                try
                    [rgb, a] = asl.characterThumb(id, 100);
                    bg = reshape(app.cardColor(), 1, 1, 3);
                    app.RoleThumb.(role).ImageSource = im2uint8(rgb .* a + bg .* (1 - a));
                catch
                    app.RoleThumb.(role).ImageSource = "";
                end
            end
        end

        function onStageDown(app)
            % 舞台の姿をつかむ (ドラッグで位置を変える)
            if isempty(app.StageLayout), return; end
            pt = app.StageAx.CurrentPoint(1, 1:2);
            hit = "";
            for role = ["buddy", "main"]                       % 後に描いた (手前の) サブを先に
                r = app.StageLayout.(role);
                if r.present && ~r.voiceOnly && pt(1) >= r.box(1) && pt(1) <= r.box(3) && pt(2) >= r.box(2) && pt(2) <= r.box(4), hit = role; break; end
            end
            if hit == "", return; end
            r = app.StageLayout.(hit);
            name = "charPos"; if hit == "main", name = "mainPos"; end
            app.Drag = struct(role=hit, dx=r.feet(1) - pt(1), dy=r.feet(2) - pt(2), name=name, t=tic);
            app.Fig.WindowButtonMotionFcn = @(~, ~) app.onStageMove();
            app.Fig.WindowButtonUpFcn = @(~, ~) app.onStageUp();
        end

        function v = stagePosFromPoint(app, pt)
            % 舞台の点 → 足元の位置 → 位置の値 (asl.stagePos)
            v = asl.stagePos(app.StageLayout.cb, pt(1) + app.Drag.dx, pt(2) + app.Drag.dy);
        end

        function onStageMove(app)
            if isempty(app.Drag), return; end
            if toc(app.Drag.t) < 0.04, return; end               % 描き直しは 25 回/秒まで
            app.Drag.t = tic;
            v = app.stagePosFromPoint(app.StageAx.CurrentPoint(1, 1:2));
            if string(app.Cfg.(app.Drag.name)) == v, return; end
            app.Cfg.(app.Drag.name) = v;
            app.refreshStage();
        end

        function onStageUp(app)
            if isempty(app.Drag), return; end
            app.Fig.WindowButtonMotionFcn = ""; app.Fig.WindowButtonUpFcn = "";
            v = app.stagePosFromPoint(app.StageAx.CurrentPoint(1, 1:2));   % Drag を消す前に (dx, dy を使う)
            d = app.Drag; app.Drag = [];
            app.onSetting(d.name, v);                           % 書き出し直しの印も立つ
            app.refreshCharPos(); app.refreshStage();
        end

        function onTestVoice(app, role)
            % 役の今の声で短い文を読む (設定タブの「声 (音声合成)」の確かめ。合成はこの PC の中、キャッシュは非公開の一時フォルダ)
            if role == "main", [v, tool] = asl.findTts(app.Cfg); else, [v, tool] = asl.charVoiceConfig(app.Cfg); end
            if strlength(tool) == 0, app.log(tr("音声合成が使えないので、声を試せません (設定タブの「声 (音声合成)」)。")); return; end
            en = string(asl.getf(app.Cfg, "audioLang", "ja")) == "en";
            if role == "main"
                if en, text = "Hello. This is the main voice. I read the slides."; else, text = "こんにちは。メインの声です。スライドのセリフを読みます。"; end
            else
                if en, text = "Hi, I am the sub. I add asides and questions."; else, text = "サブの声です。合いの手と質問を担当します。"; end
            end
            b = app.Btn.("voice_" + role); b.Enable = "off"; c = onCleanup(@() set(b, "Enable", "on")); %#ok<NASGU>
            try
                D = slc.readDict(app.Cfg.dictFile);
                [y, ~, ~] = asl.lineAudio("voicetest_" + role + "_" + app.Cfg.audioLang, text, v, fullfile(asl.privateTmp(), "voicetest"), D);
                if isempty(y), app.log(tr("声を合成できませんでした。")); return; end
                sound(y, v.sampleRate);
                app.log(sprintf(tr("%s の声: %s (%.1f 秒)"), roleLabel(role), tool, numel(y) / v.sampleRate));
            catch err
                app.log(tr("声を試せませんでした: ") + err.message);
            end
        end

        function [drop, x, y] = posRow(~, g, items, data, value, x0, y0, tip, fcn)
            % 位置の行: ドロップダウン + x, y (「位置を指定」のときだけ有効)
            pg = uigridlayout(g, [1 5], ColumnWidth={"1x", 18, 64, 18, 64}, Padding=0, ColumnSpacing=4);
            drop = uidropdown(pg, Items=items, ItemsData=data, Value=value, ValueChangedFcn=@(~, ~) fcn(), Tooltip=tip);
            uilabel(pg, Text="x", HorizontalAlignment="right");
            x = uieditfield(pg, "numeric", Value=x0, Limits=[0 1], Enable="off", ValueChangedFcn=@(~, ~) fcn());
            uilabel(pg, Text="y", HorizontalAlignment="right");
            y = uieditfield(pg, "numeric", Value=y0, Limits=[0 1], Enable="off", ValueChangedFcn=@(~, ~) fcn());
        end

        function refreshCharacters(app)
            % 役の「姿」の一覧: (出さない) / マスコット / 似顔絵 (線画) / 似顔絵 (生成)。種類は包みの kind・style (asl.listCharacters)
            if ~isfield(app.SettingFields, "mainChar"), return; end   % 登場する人のタブをまだ作っていない (開いたときに作る)
            L = asl.listCharacters();
            items = tr("(出さない)"); data = "";
            for grp = [struct(k="character", t=tr("マスコット")), struct(k="lineart", t=tr("似顔絵 (線画)")), struct(k="anime", t=tr("似顔絵 (生成)"))]
                if grp.k == "character", G = L(L.kind ~= "portrait", :); else, G = L(L.kind == "portrait" & L.style == grp.k, :); end
                if height(G) == 0, continue; end
                items = [items; grp.t + ": " + G.name + " (" + G.id + ")"]; data = [data; G.id]; %#ok<AGROW>
            end
            for nm = ["mainChar", "buddyChar"]
                dd = app.SettingFields.(nm);
                dd.Items = cellstr(items); dd.ItemsData = cellstr(data);
                v = string(app.Cfg.(nm));
                if ismember(v, ["(なし)", "(none)"]), v = ""; end
                if strlength(v) > 0 && ~ismember(v, data) && isfile(fullfile(v, "character.json"))   % 資料と一緒に置いた姿 (フォルダ)
                    nm2 = v; try, c = jsondecode(asl.readText(fullfile(v, "character.json"))); nm2 = string(c.name); catch, end
                    dd.Items = [dd.Items, {char(tr("資料の中の姿") + ": " + nm2)}]; dd.ItemsData = [dd.ItemsData, {char(v)}];
                elseif ~ismember(v, data)
                    v = "";                                          % 無い姿は「出さない」に (ログは書き出しのときに asl.roles が出す)
                end
                app.Cfg.(nm) = v; dd.Value = char(v);
            end
            if ~isempty(app.StageThumbs), app.StageThumbs = containers.Map(); end   % 絵を読み直す
            app.refreshStage();
        end

        function onMakePortrait(app, style)
            % 顔写真から似顔絵 (線画 = asl.makePortrait、生成 = asl.makeAnimePortrait。どちらもこの PC の中だけ。写真は保存しない) を作り、メインの姿にする
            [f, d] = uigetfile({'*.jpg;*.jpeg;*.png;*.bmp;*.tif;*.tiff', char(tr("写真"))}, char(tr("顔写真を選ぶ (本人の顔に限ります)")));
            figure(app.Fig);
            if isequal(f, 0), return; end
            [~, base] = fileparts(f);
            if style == "anime"
                o = app.askAnimeOptions();
                if isempty(o), return; end
                app.PortraitOpts = o;
            end
            stem = regexprep(lower(string(base)), "[^a-z0-9_]", "");      % 英数字と _ だけ (timeline の名前にそのまま使える)
            if style == "anime", id = "anime_" + stem; else, id = "portrait_" + stem; end
            id = regexprep(id, "_$", "");
            msg = tr("写真から似顔絵を作っています…"); if style == "anime", msg = tr("写真からアニメ風の似顔絵を作っています (GPU で 10〜15 分)…"); end
            dlg = uiprogressdlg(app.Fig, Title="AnimatedSlide", Message=msg, Indeterminate="on");
            c = onCleanup(@() close(dlg));
            try
                if style == "anime"
                    o = app.PortraitOpts;
                    [folder, info] = asl.makeAnimePortrait(fullfile(d, f), Id=id, Name=tr("似顔絵 (生成)") + " " + string(base), ...
                        Seed=o.seed, Steps=o.steps, Glasses=o.glasses, Extra=o.extra); how = "anime";
                else
                    [folder, info] = asl.makePortrait(fullfile(d, f), Id=id, Name=tr("似顔絵") + " " + string(base)); how = info.found;
                end
            catch e
                uialert(app.Fig, e.message, tr("似顔絵を作れませんでした")); return
            end
            app.log(sprintf(tr("似顔絵を作りました: %s (口と目の位置: %s)"), folder, how));
            app.Cfg.mainChar = id;
            app.refreshCharacters(); app.refreshAll(); app.Exported = false;
        end

        function o = askAnimeOptions(app)
            % 似顔絵 (生成) を作る前の窓: 乱数の種・生成の段数・眼鏡・指示に足す一言。やめたら []
            o = [];
            p = app.PortraitOpts;
            f = uifigure(Name=tr("似顔絵 (生成) の作り方"), Position=[0 0 520 330], WindowStyle="modal", Resize="off");
            movegui(f, "center");
            g = uigridlayout(f, [6 2], ColumnWidth={"fit", "1x"}, RowHeight={"fit", "fit", "fit", "fit", "1x", "fit"}, Padding=14, RowSpacing=8);
            uilabel(g, Text=tr("乱数の種"), Tooltip=tr("変えると別の絵になります。気に入らないときは種を変えて作り直します"));
            seed = uieditfield(g, "numeric", Value=p.seed, Limits=[0 2^31 - 1], RoundFractionalValues="on");
            uilabel(g, Text=tr("生成の段数"), Tooltip=tr("多いほど丁寧ですが時間がかかります (40 で 10〜15 分)"));
            steps = uieditfield(g, "numeric", Value=p.steps, Limits=[10 100], RoundFractionalValues="on");
            uilabel(g, Text=tr("眼鏡"));
            gl = uidropdown(g, Items=tr(["写真のとおり (無いものは足さない)", "外す"]), ItemsData=["photo", "remove"], Value=p.glasses);
            l = uilabel(g, Text=tr("指示に足す一言 (任意。例: 少しほほえむ、紺のスーツ)")); l.Layout.Column = [1 2];
            ex = uitextarea(g, Value=p.extra); ex.Layout.Column = [1 2];
            b = uigridlayout(g, [1 3], ColumnWidth={"1x", "fit", "fit"}, Padding=0); b.Layout.Column = [1 2];
            uilabel(b, Text="");
            uibutton(b, Text=tr("キャンセル"), ButtonPushedFcn=@(~, ~) uiresume(f));
            ok = uibutton(b, Text=tr("作る"), Tag="primaryButton", ButtonPushedFcn=@(src, ~) okPushed(src));
            f.CloseRequestFcn = @(~, ~) uiresume(f);
            uiwait(f);
            if isvalid(f) && isequal(ok.UserData, true)
                o = struct(seed=seed.Value, steps=steps.Value, glasses=string(gl.Value), extra=strtrim(strjoin(string(ex.Value), " ")));
            end
            if isvalid(f), delete(f); end
            function okPushed(src)
                src.UserData = true; uiresume(f);
            end
        end

        function onDraw(app, id)
            D = asl.DrawTool(Character=id, OnSaved=@(folder, c) app.onCharacterSaved(folder, c));
            app.DrawTools{end+1} = D;
            app.log(tr("お絵かきパッドを開きました。部品を描いて［保存］を押してください。"));
        end

        function onCharacterSaved(app, folder, c)
            % 描いた・直した姿は、直していた役 (サブ、無ければメイン) の姿にする
            if strlength(app.Cfg.buddyChar) > 0 || strlength(app.Cfg.mainChar) == 0, app.Cfg.buddyChar = string(c.id); else, app.Cfg.mainChar = string(c.id); end
            app.refreshCharacters();
            app.Exported = false;
            app.log(tr("キャラクターを保存しました: ") + folder + " (" + string(c.name) + tr(")。［② 書き出し］で発表窓に反映します。"));
            app.updateEnables();
        end

        function buildChatTab(app, tab)
            g = uigridlayout(tab, [6 1], RowHeight={"fit", "fit", "1x", "fit", "fit", "fit"}, Padding=12, RowSpacing=6);
            top = uigridlayout(g, [1 5], ColumnWidth={"fit", 200, "fit", "fit", "1x"}, Padding=0, ColumnSpacing=6);
            uilabel(top, Text=tr("返事を作る LLM (Ollama)"));
            app.ChatModel = uidropdown(top, Items=tr("(なし)"), ItemsData="", Value="", ...
                ValueChangedFcn=@(~, e) app.onSetting("companionModel", string(e.Value)), ...
                Tooltip=tr("PC の中の Ollama のモデル。小さいモデル (7b くらい) のほうが発表中は速いです"));
            uibutton(top, Text=tr("一覧を更新"), ButtonPushedFcn=@(~, ~) app.refreshModels());
            app.Btn.chatStart = uibutton(top, Text=tr("相棒を始める"), ButtonPushedFcn=@(~, ~) app.toggleCompanion(), ...
                Tooltip=tr("キャラクターが話しかけに答えるようにします (返事は発表窓の吹き出しと声で出ます)"));
            app.ChatStatus = uilabel(top, Text="", Tag="muted");
            notice = uilabel(g, Text=tr("■ 話しかけた言葉と発表者の声は、この PC の中だけで処理します (文字起こしは whisper.cpp、返事は Ollama、声は PC の音声合成)。ネットワークには送りません。"), ...
                WordWrap="on", Tag="notice", FontSize=11);
            app.ChatLog = uitextarea(g, Editable="off", FontSize=13, Value="");
            inp = uigridlayout(g, [1 3], ColumnWidth={"1x", 90, 90}, Padding=0, ColumnSpacing=6);
            app.ChatInput = uieditfield(inp, "text", Placeholder=tr("キャラクターに話しかける (Enter で送る)"), ...
                ValueChangedFcn=@(~, e) app.onChatSend(string(e.Value)));
            app.Btn.chatSend = uibutton(inp, Text=tr("送る"), ButtonPushedFcn=@(~, ~) app.onChatSend(string(app.ChatInput.Value)));
            app.Btn.chatClear = uibutton(inp, Text=tr("消す"), ButtonPushedFcn=@(~, ~) set(app.ChatLog, Value=""));
            mic = uigridlayout(g, [1 5], ColumnWidth={"fit", 260, 220, 140, "1x"}, Padding=0, ColumnSpacing=6);
            uilabel(mic, Text=tr("マイクで話しかける"));
            % 使うマイク (前は設定タブにしかなく、選び方がわかりにくかった)。設定タブの［マイク］と同じ値
            app.MicDrop = uidropdown(mic, Items={char(tr("(システムの既定)"))}, ItemsData={''}, ...
                Tooltip=tr("使うマイク。開くたびに一覧を読み直します (後からつないだマイクも出ます)。設定タブの［マイク］と同じです"), ...
                ValueChangedFcn=@(~, e) app.onMicChoose(string(e.Value)));
            app.MicDrop.DropDownOpeningFcn = @(src, ~) app.fillMics(src);
            app.fillMics(app.MicDrop);
            app.Btn.micStart = uibutton(mic, Text=tr("🎙 マイクを聞き始める"), ButtonPushedFcn=@(~, ~) app.toggleMic(), ...
                Tooltip=tr("発表者の声を聞き取り、名前で呼ばれたときや質問のときに返事をします"));
            app.MicLevel = uigauge(mic, "linear", Limits=[-60 0], Value=-60, ScaleColors={"green"}, ScaleColorLimits=[-60 0]);
            app.MicLabel = uilabel(mic, Text="", Tag="muted", FontSize=11);
            hint = uilabel(g, Text=tr("使い方: ［相棒を始める］→ 下の欄に書いて Enter。発表窓が開いていれば、返事は吹き出しと声で出ます。マイクを使うときは、キャラクターの名前で呼ぶか「〜ですか？」と質問の形にすると答えます (ほかは相づちだけ)。"), ...
                WordWrap="on", Tag="muted", FontSize=11);
            app.refreshModels();
        end

        function refreshModels(app)
            names = asl.ollamaModels(app.Cfg.ollamaUrl);
            if isempty(names)
                app.ChatModel.Items = {char(tr("(Ollama が見つかりません)"))}; app.ChatModel.ItemsData = {''}; app.ChatModel.Value = '';
                return
            end
            app.ChatModel.Items = cellstr(names); app.ChatModel.ItemsData = cellstr(names);
            if ismember(app.Cfg.companionModel, names), app.ChatModel.Value = char(app.Cfg.companionModel);
            else
                sz = regexp(cellstr(names), '(\d+(?:\.\d+)?)b', 'tokens', 'once');   % cellstr: モデルが 1 つでも sz{i}{1} の形にする
                v = inf(numel(names), 1);
                for i = 1:numel(names), if ~isempty(sz{i}), v(i) = str2double(sz{i}{1}); end, end
                [~, i] = min(v);
                app.ChatModel.Value = char(names(i)); app.Cfg.companionModel = names(i);
            end
        end

        function buildSettingsTab(app, tab)
            % 設定: 見出しごとの小さなタブ (0.15.0。それまでは見出しで区切った 1 枚)。列: 名前 (cfg のフィールド), 見出し, 種類, 選択肢, 説明 (ツールチップ)
            % 種類: header / dropdown (表示 = 値) / dropdown2 (表示と値を分ける) / number ([下限 上限]) / text / check / file ({フィルタ}) / mic
            % 設定の項目をここに足さないと、利用者は project.json を手で書くしかなくなる (テスト settingsCoverConfig が見る)
            items = {
                "",              tr("画面"),                     "header",    [], ""
                "uiLang",        tr("画面の言語 / Language"),    "dropdown2", {["日本語", "English"], ["ja", "en"]}, tr("選んだら［↻ 開き直す］")
                "theme",         tr("画面の明るさ"),             "dropdown2", {tr(["OS・MATLAB に合わせる", "ライト", "ダーク"]), ["auto", "light", "dark"]}, ""
                "converter",     tr("PDF の画像化"),             "dropdown",  ["pdftoppm", "photoshop"], ""
                "viewerMonitor", tr("発表窓を出すモニタ"),       "number",    [1 8], tr("2 台目があればそちらに全画面。無ければ 1 台目")
                "width",         tr("舞台の横幅 (px)"),          "number",    [320 7680], tr("発表画面の論理的な大きさ (既定 1920×1080)。スライドの画像の大きさにも使います")
                "height",        tr("舞台の縦幅 (px)"),          "number",    [180 4320], ""
                "slideOverview", tr("スライドの一覧 (T キーで好きなスライドへ)"), "check", [], tr("発表画面で T (ブラウザ版は右上の ▦) を押すと縮小図の一覧が出て、クリックか矢印 + Enter でそのスライドへ移れます (質疑で戻るときなど)。読み上げの途中で開くと、開いている間は一時停止します")
                "logo",          tr("発表画面のロゴ"),           "dropdown2", {tr(["左下", "右下", "右上", "出さない"]), ["bottomleft", "bottomright", "topright", "off"]}, tr("L キーで出し入れ。キャラクターが立つ隅なら、空いている隅 (右下 → 左下 → 右上) に移します")
                "logoOpacity",   tr("ロゴの濃さ (0〜1)"),        "number",    [0 1], ""
                "logoFile",      tr("別のロゴの画像 (PNG。空なら MSIP Lab)"), "file", {"*.png"}, ""
                "",              tr("台本"),                     "header",    [], ""
                "scriptFrom",    tr("セリフの元 (TeX・pptx にセリフを書いたとき)"), "dropdown2", {tr(["TeX・pptx のセリフ (アプリでは表示だけ)", "台本 .md (アプリで編集する)"]), ["auto", "script"]}, tr("台本にするとスライドの［📝 台本で編集する…］で書き出した台本 (.md) のセリフと @ 行を使い、アプリで編集・保存できます。TeX・pptx を直しても台本のセリフは変わりません")
                "",              tr("読み上げ (メインの声が吹き込み・音声合成のとき)"), "header", [], ""
                "narrationAuto", tr("読み終えたら次のスライドへ進む"), "check", [], ""
                "narrationGap",  tr("次のスライドへ進むまでの間 (秒)"), "number", [0 30], ""
                "narrationLock", tr("読み終えるまで先に進めない (学習用)"), "check", [], tr("読んでいる間は次へ進むキー・クリック・ホイールを受け付けません (戻るのはできます)")
                "narrationSkipSilent", tr("セリフの無いスライドは飛ばす"), "check", [], ""
                "narrationHoldSilent", tr("セリフの無いスライドでは止まる (キーで進む)"), "check", [], tr("発表者が自分で話すスライド (自己紹介など) にセリフを書かないでおくと、そこで止まり、→ で次へ進むと読み上げが続きます。［セリフの無いスライドは飛ばす］より優先します")
                "takesDir",      tr("吹き込みのフォルダ (空なら <出力先>/takes)"), "folder", [], tr("発表者の吹き込みは VoicedSlide の［● 録音］で録った slideNN.wav。同じ PDF を同じ出力先で開けばそのまま使えます。別の場所の takes フォルダ (slideNN.wav と slideNN_clicks.csv) を使うときに選びます")
                "takeWords",     tr("吹き込みを文字起こしして [*語] の時刻を合わせる"), "check", [], tr("PC の中の whisper.cpp で語の時刻を取ります (外には送りません)。無ければ録音中のクリックか文字数の比で推定")
                "audioLang",     tr("音声の言語"),               "dropdown2", {tr(["日本語 (セリフの日本語を読む)", "English (セリフの英語を読む)"]), ["ja", "en"]}, tr("[*語] の位置探しとナレーションに使うセリフ")
                "subLangs",      tr("字幕の言語 (読み上げのとき。S で出し入れ)"), "dropdown2", {tr(["なし", "日本語", "English", "日本語と English"]), ["none", "ja", "en", "ja,en"]}, ""
                "subtitle",      tr("字幕"),                     "dropdown2", {tr(["出さない", "読み上げの字幕 (メインの声が吹き込み・音声合成のとき)", "台本のセリフ (読み上げの無いとき、段階ごとに)"]), ["off", "character", "script"]}, tr("S キーで出し入れ。台本の字幕は声を合成しないので、配る資料が軽くなります")
                "subMaxChars",   tr("字幕 1 枚の文字数 (日本語。0 なら分けない)"), "number", [0 200], tr("長い文は「、」などで分けて、読み上げに合わせて順に出します")
                "subMaxCharsEn", tr("字幕 1 枚の文字数 (英語。0 なら分けない)"), "number", [0 400], tr("単語の途中では切りません")
                "subRate",       tr("台本の字幕を送る速さ (日本語。1 秒の文字数)"), "number", [1 50], tr("台本の字幕は声が無いので、分けた字幕をこの速さで読む長さだけ出して次へ送ります")
                "subRateEn",     tr("台本の字幕を送る速さ (英語。1 秒の文字数)"), "number", [1 100], ""
                "pageLang",      tr("発表画面の言語 (案内・キーの一覧・音声合成の表示)"), "dropdown2", {tr(["音声の言語に合わせる", "日本語", "English"]), ["", "ja", "en"]}, ""
                "sayMode",       tr("@say の既定の出し方"),      "dropdown2", {tr(["声と吹き出し", "声だけ", "吹き出しだけ"]), ["both", "tts", "bubble"]}, tr("台本の @say … mode= で枚ごとに変えられます")
                "",              tr("声 (音声合成): メイン (プレゼンター) の声"), "header", [], ""
                "ttsEngine",     tr("メインの声のエンジン"),         "dropdown2", {tr(["Windows 標準 (System.Speech)", "Windows 新音声 (WinRT)", "Microsoft (クラウド)", "Google (クラウド)", "外部コマンド (say・Open JTalk・pyopenjtalk など)", "GPT-SoVITS (PC の中)", "Style-Bert-VITS2 (PC の中)", "Kokoro (英語。PC の中)", "Open JTalk (pyopenjtalk。PC の中)"]), ["windows", "winrt", "microsoft", "google", "command", "sovits", "sbv2", "kokoro", "pyopenjtalk"]}, tr("メイン (プレゼンター) の声。読み上げ (音声合成) と、吹き込みの無いスライドの代読に使います (VoicedSlide と同じ設定)。サブの声が空ならこの声。Windows 以外では自動で外部コマンド (say / Open JTalk / pyopenjtalk) になります")
                "voice",         tr("メインの声の名前"),         "voice",     [], tr("エンジンが Windows 標準・WinRT のとき、この PC の声から選びます (一覧に無い名前は打ち込めます)。例: Microsoft Haruka Desktop / Microsoft Ichiro")
                "ttsCommand",    tr("外部コマンド"),             "text",      [], tr("{in} は読み上げる文のファイル、{out} は書き出す WAV。空なら PC の中の say / Open JTalk / pyopenjtalk を探します")
                "rate",          tr("メインの話速 (倍)"),        "number",    [0.5 2], ""
                "",              tr("声 (音声合成): サブ (アシスタント) の声"), "header", [], ""
                "charVoiceEngine", tr("サブの声のエンジン (空ならメインと同じ)"), "dropdown2", {tr(["(メインと同じ)", "Windows 標準 (System.Speech)", "Windows 新音声 (WinRT)", "外部コマンド (say・Open JTalk・pyopenjtalk など)", "GPT-SoVITS (PC の中)", "Style-Bert-VITS2 (PC の中)", "Kokoro (英語。PC の中)", "Open JTalk (pyopenjtalk。PC の中)"]), ["", "windows", "winrt", "command", "sovits", "sbv2", "kokoro", "pyopenjtalk"]}, tr("サブ (アシスタント) の声 (@say・質問・相棒の返事)。メインと別の声にすると自然です。英語のセリフ (音声の言語が English) を読むなら Kokoro")
                "charVoice",     tr("サブの声の名前 (空ならメインと同じ)"), "voice", [], tr("サブのエンジンの声から選びます (Windows 標準・WinRT はこの PC の声、pyopenjtalk は mei / m001、Kokoro は声の id)。一覧に無い名前は打ち込めます。空ならメインと同じ")
                "charRate",      tr("サブの話速 (倍)"),          "number",    [0.5 2], ""
                "",              tr("声 (音声合成): 共通"),      "header",    [], ""
                "ojtVoice",      tr("Open JTalk の声 (日本語。メイン)"), "dropdown2", ojtVoiceItems(), tr("エンジンが pyopenjtalk のときのメインの声 (外部コマンドで pyopenjtalk を見つけたときも)。サブは「サブの声の名前」に mei / m001。どちらも CC BY 3.0 で、動画などに表示が要ります")
                "kokoroVoice",   tr("Kokoro の声 (英語。メイン)"), "dropdown2", kokoroVoiceItems(), tr("エンジンが Kokoro のときのメインの声。サブは「サブの声の名前」に声の id。日本語は読めません")
                "dictFile",      tr("読み替え辞書 (CSV: from,to)"), "file",   {"*.csv"}, tr("空なら PDF の横の <PDF 名>_dict.csv を自動で使います (AnimatedSlide → アニメーテッドスライド など)")
                "",              tr("ポインタ"),                 "header",    [], ""
                "pointerShape",  tr("ポインタの形"),             "dropdown",  ["dot", "ring", "underline", "arrow", "spotlight"], ""
                "pointerColor",  tr("ポインタの色"),             "dropdown",  ["red", "orange", "green", "blue", "yellow"], ""
                "pointerSize",   tr("ポインタの大きさ (px)"),    "number",    [4 100], ""
                "pointerMode",   tr("ポインタ ([*語] の扱い)"),  "dropdown2", {tr(["印を段階にする (semi)", "使わない (off)"]), ["semi", "off"]}, ""
                "useOcr",        tr("見つからない語を OCR で探す"), "check",   [], tr("PDF の文字で見つからないとき、画像の文字認識で探します (Computer Vision Toolbox)")
                "",              tr("相棒 (chat)"),              "header",    [], ""
                "llmModel",      tr("LLM のモデル名 (相棒モードの質問。空なら相棒のタブのモデル)"), "text", [], tr("Ollama のモデル。相棒 (chat) の返事に使うモデルは相棒のタブで選びます")
                "companionAsrModel", tr("聞き取りのモデル (whisper.cpp の ggml-*.bin)"), "file", {"*.bin"}, tr("空なら whisper.cpp の models の small → base。日本語は small 以上が実用的")
                "micName",       tr("マイク"),                   "mic",       [], tr("空ならシステムの既定。開くたびに一覧を読み直します")
                "companionStyle", tr("相棒の口調"),              "dropdown2", {tr(["親しみやすい", "落ち着いた", "元気"]), ["friendly", "calm", "energetic"]}, tr("性格はキャラクターのタブの［性格］で")
                "companionVoice", tr("返事を声でも出す"),        "check",     [], tr("off なら吹き出しだけ")
                "companionPauseSec", tr("話し終えたと見なす無音 (秒)"), "number", [0.3 5], tr("発表者がこれだけ黙ったら、そこまでを聞き取ります")
                "companionChunkMaxSec", tr("1 回に聞き取る長さの上限 (秒)"), "number", [3 60], ""
                "companionSaveTranscript", tr("発表者の文字起こしをファイルに残す"), "check", [], tr("<出力先>/transcript_<日付>.txt。既定は残しません (PC の中だけ)")
                "companionLogText", tr("会話の本文をログにも出す"), "check",  [], tr("既定は件数だけ (本文は相棒のタブにだけ出ます)")
                "ollamaUrl",     tr("Ollama の URL (localhost だけ)"), "text", [], ""
                "",              tr("声の細かい設定"), "header", [], ""
                "cloudOptions",  tr("クラウドの音声合成の引数"), "text",      [], tr("Microsoft / Google のとき。例: VoiceName=ja-JP-NanamiNeural")
                "localOnly",     tr("PC の外に送らない"),        "check",     [], tr("on ならクラウドの音声合成には送りません (エラーにします)")
                "sovitsRoot",    tr("GPT-SoVITS の場所"),        "file",      {"*.*"}, tr("空なら探します")
                "sovitsRef",     tr("参照音声 (声を似せる元の WAV)"), "file",  {"*.wav"}, tr("3〜10 秒。同じ名前の .txt に話している文")
                "sovitsVersion", tr("GPT-SoVITS の版"),          "dropdown",  ["v2ProPlus", "v2Pro", "v4", "v2"], ""
                "sovitsModel",   tr("学習した SoVITS のモデル (.pth)"), "file", {"*.pth"}, tr("空なら学習済みのまま")
                "sovitsGpt",     tr("学習した GPT のモデル (.ckpt)"), "file",  {"*.ckpt"}, ""
                "sovitsFlatten", tr("抑揚の倍率 (GPT-SoVITS)"),  "number",    [0 2], tr("1 でそのまま、小さいほど穏やか")
                "sbv2Root",      tr("Style-Bert-VITS2 の場所"),  "file",      {"*.*"}, tr("空なら探します")
                "sbv2Model",     tr("Style-Bert-VITS2 のモデル (.safetensors)"), "file", {"*.safetensors"}, tr("同じフォルダに config.json・style_vectors.npy")
                "sbv2Intonation", tr("抑揚の倍率 (Style-Bert-VITS2)"), "number", [0 2], ""
                "sbv2Length",    tr("話す長さの倍率 (Style-Bert-VITS2)"), "number", [0.5 2], tr("大きいほどゆっくり")
                "sbv2Style",     tr("話し方のスタイル (Style-Bert-VITS2)"), "text", [], tr("モデルの style 名。空なら Neutral")
                "sbv2StyleWeight", tr("スタイルの強さ (Style-Bert-VITS2)"), "number", [0 10], ""
                "kokoroRoot",    tr("Kokoro の場所"),            "text",      [], tr("python/ と models/ のあるフォルダ。空なら ~/.local/share/slc/kokoro (Windows は %LOCALAPPDATA%\slc\kokoro)")
                "",              tr("道具"),              "header",    [], ""
                "ffmpeg",        tr("ffmpeg のパス"),            "text",      [], tr("録画・MP3 化・背景の動画の変換に使います。PATH にあれば ffmpeg のまま")
                "pdftoppm",      tr("pdftoppm のパス"),          "text",      [], tr("PDF の画像化 (Poppler)")
                "pdftotext",     tr("pdftotext のパス"),         "text",      [], tr("PDF の文字 (指し棒の位置探し)")
                "whisperCpp",    tr("whisper-cli のパス"),       "text",      [], tr("相棒の聞き取り (whisper.cpp)")
                "whisperModel",  tr("Whisper のモデル (ggml の .bin)"), "file", {"*.bin"}, tr("空なら whisper.cpp の models から探します")
                "whisperVad",    tr("Whisper の VAD のモデル"),  "file",      {"*.bin"}, tr("空なら探します (ggml-silero-*.bin)")
                "",              tr("記録と配布"),               "header",    [], ""
                "recordSession", tr("発表中のイベントを記録する (JSONL)"), "check", [], tr("<出力先>/session_*.jsonl。枚・段階・クリック・動作だけ (本文は書きません)")
                "recordWidth",   tr("録画の横幅 (px)"),          "number",    [320 3840], tr("［🎬 発表を録画する］の大きさ")
                "recordHeight",  tr("録画の縦幅 (px)"),          "number",    [180 2160], ""
                "recordFps",     tr("録画のフレームレート"),     "number",    [10 60], ""
                "recordMaxSec",  tr("録画の上限 (秒)"),          "number",    [60 14400], tr("読み終えなくてもここで止めます")
                "recordHtml",    tr("録画と一緒に、代理モードの 1 ファイルの HTML も作る"), "check", [], tr("ダブルクリックでキャラクターが全部読むページ。声は下の「MP3 にする」に従います")
                "distTitle",     tr("題名 (動画・配布物の名前)"), "text",      [], tr("動画・.aslpres・HTML のファイル名と題。空なら PDF の名前")
                "distAslpres",   tr("配布: コンテンツファイル (.aslpres) を作る"), "check", [], tr("専用ビューワー・PWA・AnimatedSlideApp で開く")
                "distFolder",    tr("配布: ブラウザで開くフォルダを作る"), "check", [], tr("index.html をダブルクリック。USB メモリや共有フォルダで配る")
                "distSingle",    tr("配布: 1 ファイルの HTML を作る"), "check", [], tr("画像と声を埋め込む。メールや LMS で配る")
                "distMp3",       tr("配布: 1 ファイルの HTML の声を MP3 にする"), "check", [], tr("ffmpeg が要ります (無ければ WAV のまま)。代理モードの資料が数分の 1 になります")
                "distLock",      tr("配布: 1 ファイルの HTML に閲覧用の合言葉を付ける"), "check", [], tr("書き出すときに合言葉 (8 文字以上) を聞きます。合言葉を知らないと中身を見られません。合言葉は保存しません (忘れると開けません)。.aslpres・フォルダには付きません")
                };
            items = [items; asl.pluginSettings()];            % 組み込みのプラグインの設定 (plugin.json。プラグインごとの見出しの下に)
            % 見出しごとに小さなタブに分ける (1 枚に 60 行を超えて並べると、下のほうが見つからなかった。Windows の指摘)
            g0 = uigridlayout(tab, [1 1], Padding=[6 6 6 6]);
            sub = uitabgroup(g0, TabLocation="top");
            heads = find(string(items(:, 3)) == "header")';
            bounds = [heads, size(items, 1) + 1];
            for h = 1:numel(heads)
                rows = heads(h) + 1 : bounds(h + 1) - 1;
                t = uitab(sub, Title=string(items{heads(h), 2}));
                app.buildSettingsRows(t, items(rows, :));
            end
        end

        function buildSettingsRows(app, tab, items)
            % 設定の項目を 1 枚に並べる (items は 5 列: 名前・見出し・種類・選択肢・説明)
            n = size(items, 1);
            g = uigridlayout(tab, [n + 1, 2], RowHeight=[repmat({26}, 1, n), {"1x"}], ColumnWidth={330, "1x"}, Padding=12, RowSpacing=6, Scrollable="on");
            for i = 1:n
                [name, label, kind, opt, tip] = items{i, :};
                name = string(name); kind = string(kind); tip = string(tip);
                lb = uilabel(g, Text=label); lb.Layout.Row = i; lb.Layout.Column = 1;
                if strlength(tip) > 0, lb.Tooltip = tip; end
                ctrl = [];
                switch kind
                    case "dropdown"
                        h = uidropdown(g, Items=opt, ValueChangedFcn=@(~, e) app.onSetting(name, string(e.Value)));
                    case "dropdown2"                   % 表示の文と値を分ける (VoicedSlide と同じ)
                        h = uidropdown(g, Items=opt{1}, ItemsData=opt{2}, ValueChangedFcn=@(~, e) app.onSetting(name, string(e.Value)));
                    case "number"
                        h = uieditfield(g, "numeric", ValueChangedFcn=@(~, e) app.onSetting(name, e.Value));
                        if ~isempty(opt), h.Limits = opt; end
                    case "text"
                        h = uieditfield(g, "text", ValueChangedFcn=@(~, e) app.onSetting(name, string(e.Value)));
                    case "voice"                       % 声の名前: エンジンの声の一覧 (打ち込みもできる。fillVoices)
                        h = uidropdown(g, Items={}, Editable="on", ValueChangedFcn=@(~, e) app.onSetting(name, string(e.Value)));
                        app.fillVoices(h, name);
                    case "check"
                        h = uicheckbox(g, Text="", ValueChangedFcn=@(~, e) app.onSetting(name, e.Value));
                    case "file"
                        fg = uigridlayout(g, [1 2], ColumnWidth={"1x", 40}, Padding=0, ColumnSpacing=4);
                        h = uieditfield(fg, "text", ValueChangedFcn=@(~, e) app.onSetting(name, string(e.Value)));
                        uibutton(fg, Text="…", ButtonPushedFcn=@(~, ~) app.onChooseSettingFile(name, opt));
                        ctrl = fg;
                    case "folder"
                        fg = uigridlayout(g, [1 2], ColumnWidth={"1x", 40}, Padding=0, ColumnSpacing=4);
                        h = uieditfield(fg, "text", ValueChangedFcn=@(~, e) app.onSetting(name, string(e.Value)));
                        uibutton(fg, Text="…", ButtonPushedFcn=@(~, ~) app.onChooseSettingFolder(name));
                        ctrl = fg;
                    case "mic"
                        h = uidropdown(g, Items={char(tr("(システムの既定)"))}, ItemsData={''}, ValueChangedFcn=@(~, e) app.onSetting(name, string(e.Value)));
                        h.DropDownOpeningFcn = @(src, ~) app.fillMics(src);
                        app.fillMics(h);
                    otherwise
                        error("asl:settingKind", "設定の種類が分かりません: %s", kind);
                end
                if isempty(ctrl), ctrl = h; end
                ctrl.Layout.Row = i; ctrl.Layout.Column = 2;
                if strlength(tip) > 0, h.Tooltip = tip; end
                app.SettingFields.(name) = h;
            end
        end

        function buildPluginTab(app, tab)
            % プラグイン: 組み込みと利用者のプラグインの一覧、取り込み、MATLAB のコードの許可 (設定の値ではないので、設定とは別のタブ)
            g = uigridlayout(tab, [5 1], RowHeight={"fit", "1x", "fit", "fit", "fit"}, Padding=12, RowSpacing=8);
            uilabel(g, Text=tr("組み込みのプラグイン (グラフ・背景・クイズ…) と、取り込んだプラグイン。取り込めるのは、宣言だけのもの (plugin.json と画像) と MATLAB のコードのもの (初めて使うときに確認します)。作り方は PLUGINS.md"), ...
                WordWrap="on", Tag="muted", FontSize=11);
            app.PluginList = uilistbox(g, Items={}, Tooltip=tr("組み込みのプラグインと、利用者が足した宣言だけのプラグイン (@ 行のひな形と画像)"));
            bg = uigridlayout(g, [1 6], ColumnWidth={"fit", "fit", "fit", "fit", "fit", "fit"}, Padding=0, ColumnSpacing=8);
            uibutton(bg, Text=tr("取り込む…"), ButtonPushedFcn=@(~, ~) app.onImportPlugin(), ...
                Tooltip=tr("宣言だけのプラグインのフォルダ (plugin.json と画像) を選んで、利用者のプラグインのフォルダにコピーします"));
            uibutton(bg, Text=tr("フォルダを開く"), ButtonPushedFcn=@(~, ~) app.onOpenPluginFolder(), ...
                Tooltip=tr("利用者のプラグインのフォルダを開きます: ") + asl.userPluginsDir());
            uibutton(bg, Text=tr("読み直す"), ButtonPushedFcn=@(~, ~) app.refreshPluginList(true));
            uibutton(bg, Text=tr("許可を取り消す"), ButtonPushedFcn=@(~, ~) app.onRevokePlugin(), ...
                Tooltip=tr("一覧で選んだ MATLAB のコードのプラグインを、次に使うときにもう一度確認するようにします"));
            uibutton(bg, Text=tr("アドオン…"), ButtonPushedFcn=@(~, ~) app.onAddons(), ...
                Tooltip=tr("アドオン (キャラクター・プラグイン・TeX のテーマをまとめたフォルダ) を足す・外す。VoicedSlide・RefactoredSlide と共通です"));
            uibutton(bg, Text=slc.tr("署名…"), ButtonPushedFcn=@(~, ~) app.onSigning(), Tooltip=slc.tr("書き出したファイルに署名を付ける設定と、署名の鍵 (作る・選ぶ・指紋・確かめる)。3 つのアプリで共通です"));
            uilabel(g, Text=tr("［許可を取り消す］は、一覧でそのプラグインを選んでから押します。取り込んだ・読み直したときは、開いている台本も読み直します。"), ...
                WordWrap="on", Tag="muted", FontSize=11);
            cg = uigridlayout(g, [1 2], ColumnWidth={"fit", "1x"}, Padding=0, ColumnSpacing=8);
            uibutton(cg, Text=tr("修了証の鍵と集計…"), ButtonPushedFcn=@(~, ~) app.onOpenCertTool(), ...
                Tooltip=tr("講師用のページをブラウザで開きます: 修了証の鍵を作る・学務情報システムの小テストの回答 (CSV) のコードを開いて表にする"));
            uilabel(cg, Text=tr("学習の記録・修了証 (@course / @summary) の講師用。ページはネットワークに何も送りません。"), ...
                WordWrap="on", Tag="muted", FontSize=11);
            app.refreshPluginList(false);
        end

        function fillVoices(app, h, name)
            % 声の名前の欄 (メイン = voice、サブ = charVoice) の一覧を、そのエンジンの声にする (0.34.0。前は打ち込むだけだった)。
            % Windows 標準・WinRT はこの PC の声 (slc.listVoices。日本語が先)、pyopenjtalk・Kokoro は SlideCore の一覧。
            % 欄は打ち込める (Editable) ので、一覧に無い名前 (前の設定・ほかの PC の声) もそのまま残る
            if isempty(h)
                if ~isfield(app.SettingFields, name) || ~isvalid(app.SettingFields.(name)), return; end   % 設定のタブをまだ作っていない
                h = app.SettingFields.(name);
            end
            engine = string(app.Cfg.ttsEngine);
            if name == "charVoice" && strlength(string(asl.getf(app.Cfg, "charVoiceEngine", ""))) > 0
                engine = string(app.Cfg.charVoiceEngine);
            end
            names = strings(0, 1); tips = strings(0, 1);
            switch engine
                case {"windows", "winrt"}                               % (string の配列では「どれか」にならない)
                    V = slc.listVoices(engine);
                    names = V.name;
                    tips = V.name + " (" + V.gender + ", " + V.language + ")";
                case "pyopenjtalk"
                    if name == "charVoice", names = string(slc.ojtVoices()); end      % メインは［Open JTalk の声］で選ぶ
                case "kokoro"
                    if name == "charVoice", names = string(slc.kokoroVoices()); end   % メインは［Kokoro の声］で選ぶ
            end
            cur = string(asl.getf(app.Cfg, name, ""));
            if strlength(cur) > 0 && ~isempty(names) && ~ismember(cur, names)
                % Windows 標準 ⇔ WinRT は同じ声の名前が少し違う ("Microsoft Haruka Desktop" ⇔ "Microsoft Haruka")。同じ声に読み替える (VoicedSlide と同じ)
                k = find(arrayfun(@(n) startsWith(cur, n + " "), names) | startsWith(names, cur + " "), 1);   % startsWith(cur, 並び) は「どれかで始まるか」の 1 つの答えになる
                if ~isempty(k)
                    cur = names(k); app.Cfg.(name) = cur; app.Exported = false;
                end
            end
            if name == "charVoice", names = [""; names(:)]; end                       % 空 = メインと同じ
            if ~ismember(cur, names), names = [cur; names(:)]; end
            h.Items = cellstr(unique(names, "stable"));
            h.Value = char(cur);
            if ismember(engine, ["windows", "winrt"]) && ~isempty(names)
                h.Tooltip = tr("この PC の声: ") + strjoin(tips, " / ");
            end
        end

        function buildDictTab(app, tab)
            % 読み替え辞書 (VoicedSlide と同じ from,to,lang)。変えるとすぐ辞書のファイル (<PDF 名>_dict.csv) に書く (0.34.0)
            g = uigridlayout(tab, [4 1], RowHeight={"fit", "fit", "1x", 30}, Padding=12, RowSpacing=8);
            uilabel(g, Tag="muted", WordWrap="on", Text=tr("読み間違える語の読みを登録します (例: AnimatedSlide → アニメーテッドスライド)。読み上げだけに使い、字幕には元の表記が出ます。言語は ja / en (空欄は ja)。変えるとすぐ辞書のファイルに保存します。"));
            app.DictLabel = uilabel(g, Text="", WordWrap="on", FontSize=11);
            app.DictTable = uitable(g, ColumnName={tr("表記 (from)"), tr("読み (to)"), tr("言語 (ja / en)")}, ...
                ColumnEditable=true, RowName={}, CellEditCallback=@(src, ~) app.onDictEdit(src));
            row = uigridlayout(g, [1 5], ColumnWidth={"fit", "fit", "fit", "fit", "1x"}, Padding=0, ColumnSpacing=8);
            uibutton(row, Text=tr("行を追加"), ButtonPushedFcn=@(~, ~) app.onDictAdd());
            uibutton(row, Text=tr("行を削除"), ButtonPushedFcn=@(~, ~) app.onDictDelete(), Tooltip=tr("表で選んだ行を消します"));
            uibutton(row, Text=tr("辞書を読込…"), ButtonPushedFcn=@(~, ~) app.onDictLoad(), Tooltip=tr("ほかの辞書の CSV を選んで、これからはそれを使います"));
            uibutton(row, Text=tr("名前を付けて保存…"), ButtonPushedFcn=@(~, ~) app.onDictSaveAs());
            app.refreshDict();
        end

        function refreshDict(app)
            % 辞書のタブ (作ってあれば) に、今の辞書のファイルの中身を出す
            if isempty(app.DictTable) || ~isvalid(app.DictTable), return; end
            try
                D = slc.readDict(app.Cfg.dictFile);
            catch e
                D = slc.readDict(""); app.log(tr("辞書を読めません: ") + e.message);
            end
            app.DictTable.Data = D;
            f = app.dictPath();
            if strlength(app.Cfg.dictFile) > 0
                app.DictLabel.Text = sprintf(tr("辞書のファイル: %s (%d 語)"), app.Cfg.dictFile, height(D));
            elseif strlength(f) > 0
                app.DictLabel.Text = sprintf(tr("辞書のファイルはまだありません。語を足すと %s に作ります (この PDF を開くと自動で使います)。"), f);
            else
                app.DictLabel.Text = tr("PDF を開くと、その横の <PDF 名>_dict.csv を使います。");
            end
        end

        function f = dictPath(app)
            % 書き込む辞書のファイル: 設定の［読み替え辞書］、無ければ PDF の横の <PDF 名>_dict.csv (setPdf が自動で使う名前)
            f = string(app.Cfg.dictFile);
            if strlength(f) == 0 && strlength(app.Cfg.pdfFile) > 0
                [d, n] = fileparts(app.Cfg.pdfFile); f = string(fullfile(d, n + "_dict.csv"));
            end
        end

        function onDictEdit(app, src)
            app.saveDict(src.Data);
        end

        function onDictAdd(app)
            D = app.DictTable.Data;
            D(end+1, :) = {"", "", string(app.Cfg.audioLang)};
            app.DictTable.Data = D;                                     % 空の行はまだ書かない (表記を入れたら書く)
            scroll(app.DictTable, "bottom");
        end

        function onDictDelete(app)
            sel = app.DictTable.Selection;
            if isempty(sel), app.log(tr("消す行を表で選んでください。")); return; end
            D = app.DictTable.Data;
            D(unique(sel(:, 1)), :) = [];
            app.DictTable.Data = D;
            app.saveDict(D);
        end

        function onDictLoad(app)
            [f, p] = uigetfile({"*.csv", tr("辞書 CSV (*.csv)")}, tr("読み替え辞書を選択"));
            figure(app.Fig);
            if isequal(f, 0), return; end
            app.Cfg.dictFile = string(fullfile(p, f)); app.Exported = false;
            app.refreshDict(); app.refreshSettingFields();
            app.log(sprintf(tr("辞書を読み込みました (%d 語): %s"), height(app.DictTable.Data), app.Cfg.dictFile));
        end

        function onDictSaveAs(app)
            def = app.dictPath(); if strlength(def) == 0, def = "dict.csv"; end
            [fn, p] = uiputfile({"*.csv", tr("辞書 CSV (*.csv)")}, tr("読み替え辞書を保存"), def);
            figure(app.Fig);
            if isequal(fn, 0), return; end
            app.Cfg.dictFile = string(fullfile(p, fn));
            app.saveDict(app.DictTable.Data);
            app.refreshSettingFields();
        end

        function saveDict(app, D)
            % 表を辞書のファイルに書く (表記の空の行は書かない)。ファイルが決まっていなければ PDF の横の <PDF 名>_dict.csv
            f = app.dictPath();
            if strlength(f) == 0
                app.log(tr("辞書を保存するには、先に PDF を開くか［名前を付けて保存…］でファイルを決めてください。")); return
            end
            D = D(strtrim(string(D.from)) ~= "", :);
            try
                writetable(D, f, Encoding="UTF-8", QuoteStrings="minimal");
            catch e
                app.log(tr("辞書を保存できません: ") + e.message); return
            end
            if string(app.Cfg.dictFile) ~= f, app.Cfg.dictFile = f; app.refreshSettingFields(); end
            app.Exported = false;                                       % 声は書き出し直しで作り直す
            app.DictLabel.Text = sprintf(tr("辞書のファイル: %s (%d 語)"), f, height(D)) + "  ・  " + tr("保存しました") + " " + string(datetime("now", Format="HH:mm:ss"));
        end

        function confirmLivePlugins(app)
            % 台本が使う、MATLAB のコードを含む利用者のプラグインのうち、まだ許可していない (コードが変わった) ものを 1 つずつ聞く
            if isempty(app.T) || height(app.T) == 0 || isdeployed, return; end   % 単独アプリは MATLAB のコードのプラグインを動かせない (asl.pluginFor が知らせる)
            for p = asl.plugins()'
                if p.builtin || p.type ~= "matlab" || ~any(ismember(p.directives, app.T.kind)) || asl.pluginApproval(p.id), continue; end
                nm = p.id; if isfield(p.manifest, "name"), nm = string(p.manifest.name); end
                v = ""; if isfield(p.manifest, "version"), v = string(p.manifest.version); end
                msg = sprintf(tr("この台本はプラグイン「%s」(%s %s) を使います。このプラグインは MATLAB のコードを含み、書き出しと発表のあいだ、この PC で実行されます。\n\n場所: %s\n\n信頼できる人が作ったものなら［実行する］を選んでください。コードを直すと、もう一度聞きます。"), nm, p.id, v, p.dir);
                sel = uiconfirm(app.Fig, msg, tr("MATLAB のコードを含むプラグイン"), Options=[tr("実行する"), tr("実行しない")], ...
                    DefaultOption=2, CancelOption=2, Icon="warning");
                if sel == tr("実行する")
                    asl.pluginApproval(p.id, "approve");
                    app.log(sprintf(tr("プラグイン %s の MATLAB のコードを許可しました。"), p.id));
                else
                    app.log(sprintf(tr("プラグイン %s は実行しません (その @ 行は使いません)。"), p.id));
                end
                asl.pluginFor();                              % どちらでも作り直す (使い回しが古い許可のまま動かないように)
                app.Exported = false;
            end
            app.refreshPluginList(false);
            app.refreshPresenterLive();
        end

        function refreshPresenterLive(app)
            % 開いている発表窓にも、プラグインの許可の変更を反映する (閉じて開き直さなくてよい)
            if ~isempty(app.Presenter) && isvalid(app.Presenter) && app.Presenter.isOpen(), app.Presenter.refreshLive(); end
        end

        function onRevokePlugin(app)
            % 設定タブの一覧で選んだ MATLAB のコードのプラグインの許可を取り消す
            % 一覧の値 (ItemsData) は id。前は表示の文の最初の「(」の後ろを id にしていて、「クイズの集計 (MATLAB)」のように
            % 名前に括弧があると "MATLAB" と読み違え、別の (無い) プラグインの許可を取り消していた (Windows で発覚)
            if isempty(app.PluginList) || isempty(app.PluginList.Value), return; end
            id = string(app.PluginList.Value);
            if strlength(id) == 0, return; end
            asl.pluginApproval(id, "revoke"); asl.pluginFor(); app.Exported = false;
            app.refreshPluginList(false);
            app.refreshPresenterLive();
            app.log(sprintf(tr("プラグイン %s の許可を取り消しました。"), id));
        end

        function refreshPluginList(app, reload)
            % 「プラグイン」のタブの一覧: 名前 (id 版) — 組み込み / 利用者: 受け持つ @ 行
            if reload
                asl.plugins(Refresh=true); asl.pluginFor(); app.Exported = false;
                % プラグインの語 (@livepoll など) が変わるので、開いている台本を読み直す。読み直さないと、取り込む前に読んだ
                % 台本の新しい語の行がセリフの一部のまま残り (字幕・読み上げに出る)、MATLAB のコードの確認も出なかった (Windows で発覚)
                if ~app.fromSource() && strlength(app.Cfg.scriptFile) > 0 && isfile(app.Cfg.scriptFile) && height(app.S) > 0
                    if app.Dirty
                        app.log(tr("プラグインが変わりました。台本を保存してから［台本を読み直す］を押してください (新しい @ 行を読むため)。"));
                    else
                        app.onReloadScript();
                    end
                end
            end
            P = asl.plugins();
            items = strings(1, numel(P));
            for i = 1:numel(P)
                p = P(i);
                v = ""; if isfield(p.manifest, "version"), v = " " + string(p.manifest.version); end
                nm = p.id; if isfield(p.manifest, "name"), nm = asl.tr(string(p.manifest.name)); end
                kind = tr("組み込み");
                if ~p.builtin && p.type == "matlab" && isdeployed
                    kind = tr("利用者 (MATLAB のコード)") + " — " + tr("単独アプリでは使えません");
                elseif ~p.builtin && p.type == "matlab"
                    kind = tr("利用者 (MATLAB のコード)") + " — " + ternary(asl.pluginApproval(p.id), tr("許可済み"), tr("未許可 (使うときに確認します)"));
                elseif ~p.builtin
                    kind = tr("利用者 (宣言だけ)");
                end
                if p.addon ~= "", kind = sprintf(tr("アドオン %s"), p.addon) + " — " + kind; end
                at = ""; if ~isempty(p.directives), at = "  @" + strjoin(p.directives, " @"); end
                items(i) = nm + "  (" + p.id + v + ") — " + kind + at;
            end
            if ~isempty(app.PluginList) && isvalid(app.PluginList)
                app.PluginList.Items = cellstr(items);
                app.PluginList.ItemsData = cellstr(string([P.id]));   % 1 つも無いとき [P.id] は double の []        % 値は id (表示の文から取り出すと、名前の括弧で読み違えた)
            end
        end

        function onAskHelp(app)
            % ヘルプ・アシスト (SlideCore の slc.helpWindow。マニュアル MANUAL.md をもとに答える)
            f = fullfile(asl.appRoot(), "MANUAL.md");
            if ~isfile(f), app.log(tr("マニュアル (MANUAL.md) が見つかりません: ") + f); return; end
            slc.helpWindow(f, App="AnimatedSlide", Cfg=app.Cfg, Lang=slc.uiLang());
        end

        function onAddons(app)
            % アドオンの窓 (SlideCore の slc.addonWindow。登録は VoicedSlide・RefactoredSlide と共通)。変えたらプラグインと姿の一覧を読み直す
            th = string(app.Cfg.theme); if ~ismember(th, ["light", "dark"]), th = ""; end
            slc.addonWindow(App="AnimatedSlide", Theme=th, OnChange=@() app.onAddonsChanged());
        end

        function onSigning(app)
            % 署名の窓 (SlideCore の slc.signWindow。設定と鍵は VoicedSlide・RefactoredSlide と共通)
            th = string(app.Cfg.theme); if ~ismember(th, ["light", "dark"]), th = ""; end
            slc.signWindow(App="AnimatedSlide", Theme=th);
        end

        function signOutputs(app, files)
            % 書き出したファイルに署名を付ける (設定で入れてあるときだけ。slc.signOutputs)。フォルダの形は対象外
            [~, msgs] = slc.signOutputs(files, App="AnimatedSlide " + extractBefore(asl.version() + " ", " "), Parent=app.Fig);
            for m = msgs', app.log("  " + m); end
        end

        function onAddonsChanged(app)
            if ~isvalid(app), return; end
            app.refreshPluginList(true);
            app.refreshCharacters();
            app.log(tr("アドオンが変わりました。プラグインと姿の一覧を読み直しました。"));
        end

        function onOpenCertTool(app)
            % 修了証の鍵と集計のページ (plugins/course/tool.html) をブラウザで開く (合言葉の欄が要るので MATLAB の窓ではなく)
            f = fullfile(asl.appRoot(), "plugins", "course", "tool.html");
            web(char(f), "-browser");
            app.log(tr("修了証の鍵と集計のページをブラウザで開きました: ") + f);
        end

        function onImportPlugin(app)
            % 宣言だけのプラグインのフォルダを利用者のプラグインのフォルダにコピーする (同じ id は入れ替える)
            src = uigetdir(pwd, tr("プラグインのフォルダ (plugin.json のあるフォルダ) を選んでください"));
            figure(app.Fig);
            if isequal(src, 0), return; end
            try
                f = fullfile(src, "plugin.json");
                if ~isfile(f), error(tr("plugin.json がありません: %s"), src); end
                m = jsondecode(asl.readText(f));
                if ~isfield(m, "id") || ~isfield(m, "type") || ~ismember(string(m.type), ["preset", "matlab"])
                    error(tr("利用者のプラグイン (type が preset か matlab で id のあるもの) ではありません: %s"), f);
                end
                id = string(m.id);
                if strlength(id) == 0 || ~isempty(regexp(id, '[^\w\-]', "once")), error(tr("id に使えない文字があります: %s"), id); end
                ud = string(asl.userPluginsDir()); src = string(slc.toAbs(src));
                if startsWith(src, ud)                     % 利用者のフォルダの中 (自分自身) は取り込めない (消してからコピーすると消える)
                    error(tr("そのフォルダはもう利用者のプラグインのフォルダの中にあります: %s"), src);
                end
                dst = fullfile(ud, id);
                tmp = fullfile(ud, "." + id + "-importing");
                if isfolder(tmp), rmdir(tmp, "s"); end
                copyfile(src, tmp);                        % 先に写してから入れ替える (途中で失敗しても前のものが残る)
                fileattrib(tmp, "+w", "", "s");            % ツールボックスで入れた見本は読み取り専用 (取り込んだものは直せるように)
                if isfolder(dst), rmdir(dst, "s"); end
                movefile(tmp, dst);
                app.refreshPluginList(true);
                app.log(sprintf(tr("プラグイン %s を取り込みました: %s"), id, dst));
            catch err
                uialert(app.Fig, err.message, tr("プラグイン"));
            end
        end

        function onOpenPluginFolder(app)
            d = asl.userPluginsDir();
            if ispc, winopen(d); elseif ismac, system("open """ + d + """"); else, system("xdg-open """ + d + """ >/dev/null 2>&1 &"); end
            app.log(tr("利用者のプラグインのフォルダ: ") + d);
        end

        function onChooseSettingFile(app, name, filter)
            if isempty(filter), filter = {"*.*"}; end
            % 始めの場所: 今の値のフォルダ。学習した声のモデルは Style-Bert-VITS2 の model_assets
            % (~/.local の下は隠しフォルダで、Linux の選ぶ窓からはたどれない)
            start = "";
            if strlength(string(app.Cfg.(name))) > 0, start = fileparts(string(app.Cfg.(name))); end
            if name == "sbv2Model" && ~isfolder(start)
                root = slc.findSbv2(app.Cfg);
                if strlength(root) > 0, start = fullfile(root, "model_assets"); end
            end
            if isfolder(start)
                [f, p] = uigetfile(filter, tr("ファイルを選択"), char(fullfile(start, filesep)));
            else
                [f, p] = uigetfile(filter, tr("ファイルを選択"));
            end
            figure(app.Fig);
            if isequal(f, 0), return; end
            app.SettingFields.(name).Value = fullfile(p, f);
            app.onSetting(name, string(fullfile(p, f)));
        end

        function onChooseSettingFolder(app, name)
            start = app.Cfg.outDir; if strlength(string(app.Cfg.(name))) > 0 && isfolder(app.Cfg.(name)), start = app.Cfg.(name); end
            d = uigetdir(start, tr("フォルダを選択"));
            figure(app.Fig);
            if isequal(d, 0), return; end
            app.SettingFields.(name).Value = d;
            app.onSetting(name, string(d));
        end

        function fillMics(app, dd)
            % マイクの選択肢 (開くたびに読み直す。後からつないだマイクも出る。VoicedSlide と同じ slc.micDevices)
            try
                [names, ~, keys] = slc.micDevices();
            catch
                names = tr("(システムの既定)"); keys = "";
            end
            dd.Items = cellstr(names); dd.ItemsData = cellstr(keys);
            v = string(app.Cfg.micName); if ~ismember(v, string(keys)), v = ""; end
            dd.Value = char(v);
        end

        function onCharPos(app, which)
            % 登場する人のタブの位置: 右 / 左 / 中央はそのまま、「位置を指定」は "x,y" (スライドの領域に対する比率) にして cfg.charPos (サブ) / cfg.mainPos (メイン) へ
            if which == "main", drop = app.MainPosDrop; ex = app.MainPosX; ey = app.MainPosY; name = "mainPos";
            else, drop = app.CharPosDrop; ex = app.CharPosX; ey = app.CharPosY; name = "charPos"; end
            v = string(drop.Value);
            xy = v == "xy";
            st = "off"; if xy, st = "on"; end
            ex.Enable = st; ey.Enable = st;
            if xy, v = string(sprintf("%.2f,%.2f", ex.Value, ey.Value)); end
            app.onSetting(name, v);
        end

        function refreshCharPos(app)
            % cfg.charPos / cfg.mainPos → 登場する人のタブ (refreshAll の自動反映では "x,y" を分けられないので、ここで)
            for r = [struct(v=string(app.Cfg.charPos), d=app.CharPosDrop, x=app.CharPosX, y=app.CharPosY), struct(v=string(asl.getf(app.Cfg, "mainPos", "outleft")), d=app.MainPosDrop, x=app.MainPosX, y=app.MainPosY)]
                if isempty(r.d) || ~isvalid(r.d), continue; end
                if contains(r.v, ",")
                    xy = str2double(split(r.v, ","));
                    r.d.Value = 'xy';
                    if numel(xy) == 2 && all(~isnan(xy)), r.x.Value = min(1, max(0, xy(1))); r.y.Value = min(1, max(0, xy(2))); end
                    r.x.Enable = "on"; r.y.Enable = "on";
                else
                    if ismember(r.v, ["right", "left", "center", "outright", "outleft"]), r.d.Value = char(r.v); end
                    r.x.Enable = "off"; r.y.Enable = "off";
                end
            end
        end

        function [pnl, gg] = panel(~, parent, title, rows, cols)
            pnl = uipanel(parent, Title=title, BorderType="none", Tag="card");
            gg = uigridlayout(pnl, [rows cols], Padding=8, RowSpacing=4, ColumnSpacing=6, Tag="card");
        end

        function th = theme(app)
            mode = "light";
            try %#ok<TRYNC>
                if app.Fig.Theme.BaseColorStyle == "dark", mode = "dark"; end
            end
            th = slc.uiTheme(mode);
        end

        function c = cardColor(app)
            th = app.theme(); %#ok<NASGU>
            try
                base = app.Fig.Color;
            catch
                base = [1 1 1];
            end
            if mean(base) < 0.5, c = min(1, base + 0.06); else, c = [1 1 1]; end
        end

        function applyTheme(app)
            th = app.theme();
            for h = findall(app.Fig, Tag="primary")', h.FontColor = th.primary; end
            for h = findall(app.Fig, Tag="section")', h.FontColor = th.primary; end
            for h = findall(app.Fig, Tag="line")', h.BackgroundColor = th.line; end
            for h = findall(app.Fig, Tag="muted")', h.FontColor = th.muted; end
            for h = findall(app.Fig, Tag="hint")', h.FontColor = th.muted; end
            for h = findall(app.Fig, Tag="primaryFill")', h.BackgroundColor = th.fill; h.FontColor = th.onPrimary; end
            for h = findall(app.Fig, Tag="notice")', h.FontColor = th.ngText; end
            % ロゴは文字が暗いので、ダークのときだけ薄い下地を敷く (ライトはテーマに任せる)
            for h = findall(app.Fig, Tag="logo")'
                if isempty(th.logoBg), h.BackgroundColor = "none"; else, h.BackgroundColor = th.logoBg; end
            end
            for h = findall(app.Fig, Tag="card")'
                if isprop(h, "BackgroundColor"), h.BackgroundColor = app.cardColor(); end
            end
            app.refreshSteps();
        end
    end

    %% ===== 表示の更新 =====
    methods (Access = private)
        function refreshAll(app)
            app.setPathLabel(app.PdfLabel, app.Cfg.pdfFile);
            if app.ScriptSource == "tex"
                app.setPathLabel(app.ScriptLabel, app.Cfg.texFile);
            elseif app.ScriptSource == "pptx"
                app.setPathLabel(app.ScriptLabel, app.Cfg.pptxFile);
            else
                app.setPathLabel(app.ScriptLabel, app.Cfg.scriptFile);
            end
            app.setPathLabel(app.OutLabel, app.Cfg.outDir);
            app.refreshSettingFields();
            app.refreshCharPos();
            app.refreshStage();
            if ~isempty(app.MicDrop) && isvalid(app.MicDrop), app.fillMics(app.MicDrop); end   % 相棒のタブのマイク (cfg.micName)
            app.refreshList();
            app.refreshSlide();
            app.refreshSteps();
            app.updateEnables();
        end

        function refreshSettingFields(app)
            % 設定の欄 (作ってあるものだけ。タブは初めて開いたときに作る) に今の設定を入れる
            for f = string(fieldnames(app.SettingFields))'
                if isfield(app.Cfg, f)
                    h = app.SettingFields.(f);
                    v = app.Cfg.(f);
                    try
                        if isa(h, "matlab.ui.control.DropDown") && h.Editable == "on"
                            h.Value = char(string(v));                  % 打ち込める欄 (声の名前) は一覧に無い値もそのまま
                        elseif isa(h, "matlab.ui.control.DropDown")
                            if ~isempty(h.ItemsData)
                                if ismember(string(v), string(h.ItemsData)), h.Value = char(string(v)); end
                            elseif ismember(string(v), string(h.Items)), h.Value = char(string(v)); end
                        else
                            h.Value = v;
                        end
                    catch
                    end
                end
            end
        end

        function setPathLabel(~, lbl, p)
            if strlength(p) == 0, lbl.Text = tr("(未選択)"); lbl.Tooltip = ""; return; end
            [~, n, e] = fileparts(p);
            lbl.Text = n + e; lbl.Tooltip = p;
        end

        function refreshList(app)
            n = height(app.S);
            if n == 0, app.SlideTable.Data = {}; return; end
            steps = zeros(n, 1);
            for k = 1:n
                [~, marks] = slc.parseMarkers(app.S.(app.narrVar())(k));
                steps(k) = numel(marks);
            end
            data = cell(n, 3);
            for k = 1:n
                txt = slc.parseMarkers(app.S.(app.narrVar())(k));
                if strlength(txt) > 24, txt = extractBefore(txt, 24) + "…"; end
                data(k, :) = {k, steps(k), char(txt)};
            end
            app.SlideTable.Data = data;
            if app.Sel >= 1 && app.Sel <= n, app.SlideTable.Selection = app.Sel; end
        end

        function refreshSlide(app)
            n = height(app.S);
            cla(app.Axes);
            if n == 0
                app.SlideLabel.Text = tr("スライドがありません"); app.TextArea.Value = ""; app.DirLabel.Value = ""; return
            end
            k = app.Sel;
            app.SlideLabel.Text = sprintf(tr("スライド %d / %d"), k, n);
            if app.ScriptSource == "tex", app.SlideLabel.Text = app.SlideLabel.Text + tr(" (TeX のセリフ・表示だけ)"); end
            if app.ScriptSource == "pptx", app.SlideLabel.Text = app.SlideLabel.Text + tr(" (PowerPoint のノート・表示だけ)"); end
            app.TextArea.Value = app.S.(app.narrVar())(k);
            if app.narrVar() == "textEn", app.TextLabel.Text = tr("セリフ (English。[*語] が段階になります)");     % 音声の言語のセリフを出す (0.17.0。英語だけの TeX でも空にならない)
            else, app.TextLabel.Text = tr("セリフ (日本語。[*語] が段階になります)"); end
            app.TextArea.Editable = matlab.lang.OnOffSwitchState(~app.fromSource());
            app.DirLabel.Editable = matlab.lang.OnOffSwitchState(~app.fromSource());
            if app.fromSource(), app.DirCaption.Text = tr("このスライドの @ 行 (TeX・pptx のもの。表示だけ)");
            else, app.DirCaption.Text = tr("このスライドの @ 行 (キャラクター・グラフの指示。1 行に 1 つ)"); end
            app.showDirLines(k);
            if k <= numel(app.Imgs) && isfile(app.Imgs(k))
                im = imshow(imread(app.Imgs(k)), Parent=app.Axes);
                im.ButtonDownFcn = @(~, e) app.onImageClick(e);
            end
        end

        function select(app, k)
            if height(app.S) == 0, return; end
            app.commitText();
            app.commitDirectives();
            app.Sel = max(1, min(k, height(app.S)));
            app.SlideTable.Selection = app.Sel;
            app.refreshSlide();
        end

        function log(app, msg)
            line = string(datetime("now", Format="HH:mm:ss")) + "  " + string(msg);
            old = app.Log.Value;
            if isequal(old, {''}), old = {}; end
            app.Log.Value = [old; cellstr(splitlines(line))];
            if app.Ready, scroll(app.Log, "bottom"); drawnow limitrate; end
        end

        function updateEnables(app)
            if isempty(app.Fig) || ~isvalid(app.Fig), return; end      % 閉じたあと (delete の中) は何もしない
            hasPdf = strlength(app.Cfg.pdfFile) > 0 && isfile(app.Cfg.pdfFile);
            hasScript = height(app.S) > 0;
            open = ~isempty(app.Presenter) && isvalid(app.Presenter) && app.Presenter.isOpen();
            chatOn = ~isempty(app.Companion) && isvalid(app.Companion);
            rules = {
                "images",       hasPdf,           tr("PDF を選んでください")
                "export",       hasPdf,           tr("PDF を選んでください")
                "present",      hasPdf,           tr("PDF を選んでください")
                "closePresent", open,             tr("発表窓は開いていません")
                "distribute",   hasPdf,           tr("PDF を選んでください")
                "record",       hasPdf,           tr("PDF を選んでください")
                "voicedSlide",  hasPdf,           tr("PDF を選んでください")
                "saveScript",   hasScript && ~app.fromSource(), tr("TeX・PowerPoint に書いたセリフです。［📝 台本で編集する…］で台本に移すと保存できます")
                "saveScriptAs", hasScript && ~app.fromSource(), tr("TeX・PowerPoint に書いたセリフです。［📝 台本で編集する…］で台本に移すと保存できます")
                "toScript",     hasScript && app.fromSource(),  tr("もう台本 (.md) のセリフです (アプリで編集できます)")
                "reload",       strlength(app.Cfg.scriptFile) > 0 && ~app.fromSource(), tr("台本を開いていません")
                "recompile",    strlength(app.Cfg.texFile) > 0 || strlength(app.Cfg.pptxFile) > 0,  tr("TeX・pptx を開いていません")
                "chatSend",     true,             ""
                "chatClear",    true,             ""
                "chatStart",    true,             ""
                "micStart",     chatOn || true,   ""
                };
            for i = 1:size(rules, 1)
                if ~isfield(app.Btn, rules{i, 1}), continue; end
                b = app.Btn.(rules{i, 1});
                if ~isvalid(b), continue; end
                b.Enable = rules{i, 2} && ~app.Busy;
                if ~isstruct(b.UserData) || ~isfield(b.UserData, "tip"), b.UserData = struct(tip=string(b.Tooltip)); end   % 元の説明 (VoicedSlide と同じ)
                if rules{i, 2}, b.Tooltip = b.UserData.tip; else, b.Tooltip = rules{i, 3}; end   % 前は使えるようになっても「PDF を選んでください」が残った
            end
            app.refreshSteps();
        end
    end

    %% ===== コールバック =====
    methods (Access = private)
        function onSelectSlide(app, e)
            if ~isempty(e.Selection), app.select(e.Selection(1)); end
        end

        function onImageClick(app, e)
            if height(app.S) == 0 || e.Button ~= 1, return; end
            k = app.Sel;
            cb = [0 0 app.Cfg.width app.Cfg.height];
            if ~isempty(app.Timeline) && k <= numel(app.Timeline.slides)
                sl = app.Timeline.slides(k); if iscell(sl), sl = sl{1}; end
                cb = sl.cb(:)';
            end
            p = e.IntersectionPoint;
            u = (p(1) - 0.5 - cb(1)) / cb(3); v = (p(2) - 0.5 - cb(2)) / cb(4);
            if u < 0 || u > 1 || v < 0 || v > 1, return; end
            tag = sprintf("[*%.2f,%.2f]", u, v);
            clipboard("copy", char(tag));
            app.ClickLabel.Text = tag + tr(" をコピーしました。セリフの指したい位置に貼り付けてください");
            hold(app.Axes, "on"); plot(app.Axes, p(1), p(2), "o", MarkerSize=14, LineWidth=2, Color=[0.9 0.1 0.1]); hold(app.Axes, "off");
        end

        function v = narrVar(app)
            % 一覧・セリフの欄に出すセリフの列 (音声の言語。"text" = 日本語、"textEn" = 英語)
            v = slc.langVar(string(asl.getf(app.Cfg, "audioLang", "ja")));
        end

        function commitText(app)
            if height(app.S) == 0 || app.fromSource(), return; end
            t = strjoin(string(app.TextArea.Value), " ");
            t = strtrim(regexprep(t, '\s+', ' '));
            v = app.narrVar();
            if t ~= app.S.(v)(app.Sel)
                app.S.(v)(app.Sel) = t; app.Dirty = true; app.Exported = false;
                app.refreshList(); app.refreshSteps();
            end
        end

        function lines = dirLines(app, k)
            % スライド k の @ 行の欄の中身: VoicedSlide の枚ごとの設定 (@rate など。台本に書く形) と、AnimatedSlide の @ 行 (書いた順)
            lines = strings(0, 1);
            for v = ["rate", "padBefore", "padAfter"]
                if ~isnan(app.S.(v)(k)), lines(end+1, 1) = "@" + v + " " + string(app.S.(v)(k)); end %#ok<AGROW>
            end
            if ~isempty(app.T)
                R = sortrows(app.T(app.T.slide == k, :), "order");
                lines = [lines; R.raw(:)];
            end
        end

        function showDirLines(app, k)
            lines = app.dirLines(k);
            if isempty(lines), app.DirLabel.Value = ""; else, app.DirLabel.Value = cellstr(lines); end
        end

        function commitDirectives(app)
            % @ 行の欄 → T (このスライドの行を置き換える) と S の rate・padBefore・padAfter。読み方は台本と同じ (asl.readScript)
            if height(app.S) == 0 || app.fromSource() || isempty(app.DirLabel) || ~isvalid(app.DirLabel), return; end
            k = app.Sel;
            v = strtrim(string(app.DirLabel.Value)); v = v(strlength(v) > 0);
            if isequal(v(:), app.dirLines(k)), return; end
            bad = v(~startsWith(v, "@"));
            tmp = fullfile(asl.privateTmp(), "directives_edit.md");     % 台本の一部なので非公開の一時フォルダに
            c = onCleanup(@() deleteIfFile(tmp));
            writeText(tmp, ["# slide 1"; v(startsWith(v, "@"))]);
            [S1, T1] = asl.readScript(tmp, 1, "");
            known = [T1.raw; v(~cellfun(@isempty, regexp(v, '^@(rate|padBefore|padAfter)\s+[-+0-9.eE]+\s*$', "once")))];
            bad = [bad; setdiff(v(startsWith(v, "@")), known, "stable")];
            if ~isempty(bad)
                uialert(app.Fig, sprintf(tr("次の行は @ 行として読めません。直してください (@char・@say・@cue・@chart・@rate など):\n%s"), strjoin(bad, newline)), tr("@ 行"));
                return                                                 % 欄はそのまま (直してもらう)。T は変えない
            end
            T1.slide(:) = k;
            app.T = sortrows([app.T(app.T.slide ~= k, :); T1], ["slide", "order"]);
            for nm = ["rate", "padBefore", "padAfter"], app.S.(nm)(k) = S1.(nm)(1); end
            app.showDirLines(k);                                       % 読んだ形 (@rate などを先に) に並べ直す
            app.Dirty = true; app.Exported = false;
            app.refreshSteps(); app.updateEnables();
        end

        function onSetting(app, name, v)
            if name == "uiLang", app.onUiLang(v); return; end
            if name == "scriptFrom", app.Cfg.scriptFrom = string(v); app.switchScriptSource(); return; end
            if name == "micName", app.onMicChoose(v); return; end     % 相棒のタブのマイクの選択とそろえる
            app.Cfg.(name) = v;
            if name == "theme", theme(app.Fig, v); app.applyTheme(); end
            if ismember(name, ["mainChar", "mainVoice", "mainPos", "mainScale", "buddyChar", "buddyVoice", "charPos", "charScale"]), app.refreshStage(); end
            if ismember(name, ["pointerShape", "pointerColor", "pointerSize", "pointerMode", "useOcr", "mainChar", "mainVoice", "mainPos", "mainScale", "mainAppear", "buddyChar", "buddyVoice", "buddyAsks", "charPos", "charScale", "charBackdrop", ...
                               "logo", "logoOpacity", "logoFile", "sayMode", "subtitle", "subMaxChars", "subMaxCharsEn", "subRate", "subRateEn", "width", "height", ...
                               "narrationAuto", "narrationGap", "narrationLock", "narrationSkipSilent", "narrationHoldSilent", "takesDir", "takeWords", "studentEvery", "audioLang", "subLangs", "slideOverview", ...
                               "ttsEngine", "voice", "ttsCommand", "rate", "charVoiceEngine", "charVoice", "charRate", "dictFile", "llmModel", "pageLang", "charPersonality", ...
                               "companionModel", "ollamaUrl", "companionStyle", "localOnly", "cloudOptions"]) ...
                    || ismember(name, pluginSettingNames())             % プラグインの設定も書き出し直しが要る
                app.Exported = false;
            end
            if name == "charPersonality", app.log(tr("性格を変えました (相棒を始め直すと反映。相棒モードは書き出し直し)。")); end
            if name == "audioLang", app.refreshList(); app.refreshSlide(); app.refreshSteps(); end   % 一覧とセリフの欄をその言語のセリフに
            if ismember(name, ["ttsEngine", "charVoiceEngine"]), app.fillVoices([], "voice"); app.fillVoices([], "charVoice"); end   % 声の一覧をそのエンジンの声に
            if name == "dictFile", app.refreshDict(); end
            app.updateEnables();
        end

        function onChoosePdf(app)
            [f, p] = uigetfile({"*.pdf;*.tex;*.pptx", tr("スライド (PDF / beamer の TeX / PowerPoint)"); "*.pdf", "PDF"; "*.tex", "tex"; "*.pptx", "PowerPoint"}, tr("スライド"));
            figure(app.Fig);
            if isequal(f, 0), return; end
            app.Cfg.texFile = ""; app.Cfg.pptxFile = "";
            if endsWith(lower(string(f)), ".tex")
                app.Cfg.texFile = string(fullfile(p, f));
                app.runStep(@app.doCompile);
            elseif endsWith(lower(string(f)), ".pptx")
                app.Cfg.pptxFile = string(fullfile(p, f));
                app.runStep(@app.doPptx);
            else
                app.setPdf(fullfile(p, f));
            end
        end

        function tf = fromSource(app)
            % セリフを元のファイル (TeX・pptx) から読んだか (アプリでは表示だけ)
            tf = ismember(app.ScriptSource, ["tex", "pptx"]);
        end

        function doPptx(app, dlg)
            % PowerPoint で PDF に書き出して開く (ノートのセリフと @ 行は setPdf が読む)。
            % 書き出せない (PowerPoint が無い・Windows でない) ときは、同じ名前の PDF が .pptx の横にあればそれを使う
            if strlength(app.Cfg.pptxFile) == 0, error(tr("pptx を選んでください。")); end
            dlg.Indeterminate = "on";
            dlg.Message = tr("PowerPoint のノートを読んでいます…");
            [~, info] = slc.readPptxNotes(app.Cfg.pptxFile);
            [p, name] = fileparts(app.Cfg.pptxFile);
            pdf = string(fullfile(p, name + ".pdf"));
            try
                dlg.Message = tr("PowerPoint で PDF に書き出しています…");
                app.log(dlg.Message);
                pdf = slc.pptxToPdf(app.Cfg.pptxFile, pdf, info.anim);
                app.log(tr("PDF に書き出しました: ") + pdf);
            catch e
                if ~isfile(pdf)
                    error(tr("PowerPoint で PDF に書き出せません (%s)。PowerPoint で PDF に書き出し、同じ名前で .pptx の横に置いてください。"), e.message);
                end
                app.log(tr("注意: ") + e.message);
                app.log(tr("同じ名前の PDF を使います: ") + pdf);
                if any([info.anim.expand])
                    app.log(tr("注意: アニメーションの段階 (@click) は、PowerPoint で書き出したときだけページに分かれます。"));
                end
            end
            app.setPdf(pdf);
        end

        function doCompile(app, dlg)
            % tex を組版して開く (セリフと @ 行は PDF に埋め込まれたものを読む)。pptx なら PDF に書き出し直してノートを読み直す
            if strlength(app.Cfg.pptxFile) > 0, app.doPptx(dlg); return; end
            if strlength(app.Cfg.texFile) == 0, error(tr("TeX を選んでください。")); end
            dlg.Message = tr("組版しています (LuaLaTeX)…");
            pdf = asl.compileTex(app.Cfg.texFile);
            app.log(tr("組版しました: ") + pdf);
            app.setPdf(pdf);
        end

        function setPdf(app, pdf)
            tex = app.Cfg.texFile; pptx = app.Cfg.pptxFile;
            [d, n] = fileparts(pdf);
            pj = fullfile(d, n + "_project.json");
            newPdf = string(pdf) ~= string(app.Cfg.pdfFile);           % 同じ PDF (再組版・プロジェクトを開いた後・開き直し) なら今の設定のまま
            if isfile(pj) && newPdf                                    % (0.33.0。前は再組版でも project.json を読み直し、保存していない設定が戻っていた)
                % 同名のプロジェクトがあれば読む。JSON に無い項目 (リポジトリに入れた部分的な設定など) は PDF の場所から決める
                saved = jsondecode(asl.readText(pj));
                app.Cfg = asl.loadProject(pj);
                app.log(tr("プロジェクトを読みました: ") + pj);
                if ~isfield(saved, "outDir") || strlength(string(saved.outDir)) == 0, app.Cfg.outDir = fullfile(d, n + "_out"); end
                if ~isfield(saved, "scriptFile") || strlength(app.Cfg.scriptFile) == 0, app.Cfg.scriptFile = fullfile(d, n + "_script.md"); end
            else
                app.Cfg.outDir = fullfile(d, n + "_out");
                if strlength(app.Cfg.scriptFile) == 0 || ~isfile(app.Cfg.scriptFile)
                    app.Cfg.scriptFile = fullfile(d, n + "_script.md");
                end
            end
            app.Cfg.pdfFile = pdf;                                      % プロジェクトは開いた PDF のもの
            if strlength(tex) > 0, app.Cfg.texFile = tex; end
            app.Cfg.pptxFile = pptx;
            dictFile = fullfile(d, n + "_dict.csv");                  % 読み替え辞書 (VoicedSlide と同じ from,to)
            if strlength(app.Cfg.dictFile) == 0 && isfile(dictFile), app.Cfg.dictFile = dictFile; end
            app.refreshDict();                                          % 読み替え辞書のタブ (作ってあれば)
            try
                nPages = pdfinfo(pdf).NumPages;
            catch e
                app.log(tr("PDF を読めません: ") + e.message); return
            end
            imgs = string(fullfile(app.Cfg.outDir, "slides", compose("slide%02d.png", (1:nPages)')));
            if all(isfile(imgs)), app.Imgs = imgs; else, app.Imgs = strings(0, 1); end
            app.readNarration(nPages);
            app.Exported = isfile(fullfile(app.Cfg.outDir, "viewer", "timeline.json"));
            app.Sel = 1;
            app.refreshAll();
            if newPdf, app.SavedCfg = string(jsonencode(app.Cfg)); end         % 開いたときの設定 (終了のときに比べる)
        end

        function readNarration(app, nPages)
            % セリフと @ 行を読む。元は設定の［セリフの元］(cfg.scriptFrom): "auto" なら PDF に埋め込んだ TeX のセリフ・pptx のノート
            % (アプリでは表示だけ) があればそれ、無ければ台本 (.md)。"script" なら台本 (0.33.0。台本がまだ無ければ TeX・pptx のもの)
            pdf = app.Cfg.pdfFile; pptx = app.Cfg.pptxFile;
            useScript = string(asl.getf(app.Cfg, "scriptFrom", "auto")) == "script" && strlength(app.Cfg.scriptFile) > 0 && isfile(app.Cfg.scriptFile);
            app.ScriptSource = "file";
            if useScript
                app.loadScript(app.Cfg.scriptFile, nPages);
                if strlength(app.Cfg.texFile) > 0 || strlength(pptx) > 0
                    app.log(tr("セリフは台本 (.md) から読みました (設定の［セリフの元］が台本)。TeX・pptx のセリフは使いません。"));
                end
                return
            end
            if strlength(pptx) > 0, app.readPptxNotes(nPages); return; end
            % PDF にセリフが埋め込まれていれば (tex で書いたもの) それを使う。この場合アプリは表示だけ
            try
                [S2, T2, ~, found] = asl.readTexNarration(pdf, nPages, slc.popplerTool(app.Cfg, "pdfdetach"));
            catch
                found = false;
            end
            if found
                app.S = S2; app.T = T2; app.ScriptSource = "tex"; app.Dirty = false;
                app.log(sprintf(tr("PDF %d ページ。TeX に書いたセリフを読みました (%d 枚、@ 行 %d)。アプリでは表示だけです。"), ...
                    nPages, sum(strlength(S2.(app.narrVar())) > 0), height(T2)));
                app.log(tr("  アプリで編集するには［📝 台本で編集する…］で台本 (.md) に移します。"));
            elseif isfile(app.Cfg.scriptFile)
                app.loadScript(app.Cfg.scriptFile, nPages);
            else
                app.S = slc.emptyScript(nPages); app.T = emptyDirectives(); app.Dirty = false;
                app.log(sprintf(tr("PDF %d ページ。台本がないので空のセリフを作りました (%s に保存します)。"), nPages, app.Cfg.scriptFile));
            end
        end

        function switchScriptSource(app)
            % 設定の［セリフの元］を変えた: 読み直す (保存していないセリフがあれば先に聞く)
            if strlength(app.Cfg.pdfFile) == 0 || ~isfile(app.Cfg.pdfFile), app.updateEnables(); return; end
            app.commitText(); app.commitDirectives();
            if app.Dirty && ~app.fromSource()
                a = uiconfirm(app.Fig, tr("台本に未保存の変更があります。保存しますか?"), tr("セリフの元"), ...
                    Options=tr(["保存する", "保存しない"]), DefaultOption=1);
                if a == tr("保存する"), app.onSaveScript(); end
            end
            if app.Cfg.scriptFrom == "script" && ~isfile(app.Cfg.scriptFile)
                app.log(tr("台本 (.md) がまだありません。［📝 台本で編集する…］で TeX・pptx のセリフを台本に移してください。"));
            end
            app.readNarration(pdfinfo(app.Cfg.pdfFile).NumPages);
            app.Exported = false;
            app.Sel = min(max(1, app.Sel), max(1, height(app.S)));
            app.refreshAll();
        end

        function readPptxNotes(app, nPages)
            % PowerPoint のノートをセリフと @ 行にする (表示だけ)。ページ数が PDF と違えば知らせる
            [S2, T2, info] = asl.readPptx(app.Cfg.pptxFile, nPages, app.Cfg.outDir);
            nNotes = numel(info.slide);
            if nNotes ~= nPages
                app.log(sprintf(tr("注意: ノートから %d ページ分のセリフを読みましたが、PDF は %d ページです。PowerPoint で書き出し直してください。"), nNotes, nPages));
            end
            app.S = S2; app.T = T2; app.ScriptSource = "pptx"; app.Dirty = false;
            app.log(sprintf(tr("PDF %d ページ。PowerPoint のノートを読みました (スライド %d 枚、非表示 %d 枚、セリフ %d 枚、@ 行 %d)。アプリでは表示だけです。"), ...
                nPages, info.nSlides, numel(info.hidden), sum(strlength(S2.(app.narrVar())) > 0), height(T2)));
        end

        function onLoadScript(app)
            [f, p] = uigetfile({"*.md;*.csv", tr("台本")}, tr("台本"));
            figure(app.Fig);
            if isequal(f, 0), return; end
            app.commitText(); app.commitDirectives();
            if app.Dirty && ~app.fromSource()
                a = uiconfirm(app.Fig, tr("台本に未保存の変更があります。保存しますか?"), tr("台本"), ...
                    Options=tr(["保存する", "保存しない", "やめる"]), DefaultOption=1, CancelOption=3);
                if a == tr("やめる"), return; end
                if a == tr("保存する"), app.onSaveScript(); end
            end
            if app.fromSource()                                         % TeX・pptx のセリフの代わりに、選んだ台本を使う
                app.Cfg.scriptFrom = "script";
                app.log(tr("これからは台本 (.md) のセリフを使います (設定の［セリフの元］で TeX・pptx に戻せます)。"));
            end
            app.Cfg.scriptFile = string(fullfile(p, f));
            n = height(app.S); if n == 0, n = NaN; end
            app.loadScript(app.Cfg.scriptFile, n);
            app.refreshAll();
        end

        function onReloadScript(app)
            if strlength(app.Cfg.scriptFile) == 0, return; end
            n = height(app.S); if n == 0, n = NaN; end
            app.loadScript(app.Cfg.scriptFile, n);
            app.refreshAll();
        end

        function loadScript(app, f, n)
            try
                [app.S, app.T] = asl.readScript(f, n, app.Cfg.outDir);
                app.ScriptSource = "file"; app.Dirty = false; app.Exported = false;
                app.log(sprintf(tr("台本を読みました: %s (%d 枚、@ 行 %d)"), f, height(app.S), height(app.T)));
            catch e
                app.log(tr("台本を読めません: ") + e.message);
            end
        end

        function onSaveScript(app)
            app.commitText(); app.commitDirectives();
            if app.fromSource() || height(app.S) == 0, return; end
            f = string(app.Cfg.scriptFile);
            [~, ~, ext] = fileparts(f);
            if strlength(f) == 0 || lower(ext) ~= ".md", app.onSaveScriptAs(); return; end   % .csv・フォルダの台本は .md に書き直す
            app.writeScriptFile(f);
        end

        function onSaveScriptAs(app)
            app.commitText(); app.commitDirectives();
            if app.fromSource() || height(app.S) == 0, return; end
            def = string(app.Cfg.scriptFile);
            if strlength(def) == 0 || ~endsWith(lower(def), ".md")
                [d, n] = fileparts(app.Cfg.pdfFile); def = fullfile(d, n + "_script.md");
            end
            [f, p] = uiputfile({"*.md", tr("台本 (.md)")}, tr("台本を保存"), char(def));
            figure(app.Fig);
            if isequal(f, 0), return; end
            app.Cfg.scriptFile = string(fullfile(p, f));
            app.writeScriptFile(app.Cfg.scriptFile);
            app.refreshAll();
        end

        function writeScriptFile(app, f)
            % セリフと @ 行を台本 (.md) に書く (asl.writeScript。台本のコメントと空行の並びは残らない)
            asl.writeScript(f, app.S, app.T);
            app.Dirty = false;
            app.log(tr("台本を保存しました: ") + f);
            app.updateEnables();
        end

        function onToScript(app)
            % TeX・pptx のセリフと @ 行を台本 (.md) に書き出し、これからはアプリで編集する (設定の［セリフの元］= 台本)
            if ~app.fromSource() || height(app.S) == 0, return; end
            if app.ScriptSource == "tex", src = "TeX"; else, src = "PowerPoint"; end
            f = string(app.Cfg.scriptFile);
            if strlength(f) == 0 || ~endsWith(lower(f), ".md")
                [d, n] = fileparts(app.Cfg.pdfFile); f = string(fullfile(d, n + "_script.md"));
            end
            [~, fn, fe] = fileparts(f);
            msg = sprintf(tr("%s に書いたセリフと @ 行を台本 %s に書き出し、これからはアプリで編集します。\n\n・%s を直しても、台本のセリフは変わりません (スライドは［再組版］で作り直せます)。\n・%s のセリフに戻すには、設定の［セリフの元］を変えます。"), src, fn + fe, src, src);
            if isfile(f)
                a = uiconfirm(app.Fig, msg + newline + newline + sprintf(tr("台本 %s はもうあります。"), fn + fe), tr("台本で編集する"), ...
                    Options=tr(["上書きする", "今の台本を開く", "やめる"]), DefaultOption=2, CancelOption=3, Icon="warning");
            else
                a = uiconfirm(app.Fig, msg, tr("台本で編集する"), Options=tr(["書き出す", "やめる"]), DefaultOption=1, CancelOption=2, Icon="info");
            end
            if a == tr("やめる"), return; end
            app.Cfg.scriptFile = f; app.Cfg.scriptFrom = "script";
            if a == tr("今の台本を開く")
                app.loadScript(f, height(app.S));
            else
                app.ScriptSource = "file";
                app.writeScriptFile(f);
            end
            app.refreshAll();
            app.log(sprintf(tr("これからは台本 %s のセリフを使います (設定の［セリフの元］で %s に戻せます)。"), f, src));
        end

        function onChooseOut(app)
            d = uigetdir(app.Cfg.outDir, tr("出力先"));
            figure(app.Fig);
            if isequal(d, 0), return; end
            app.Cfg.outDir = string(d); app.Exported = false; app.refreshAll();
        end

        function onUiLang(app, v)
            % 画面の言語を選んだ: この PC の設定 (VoicedSlide と共通) に保存し、［↻ 開き直す］で反映する
            v = string(v);
            setpref("VoicedSlide", "uiLang", v);
            if ~isempty(app.LangDrop) && isvalid(app.LangDrop) && app.LangDrop.Value ~= v, app.LangDrop.Value = v; end
            if isfield(app.SettingFields, "uiLang") && isvalid(app.SettingFields.uiLang) && app.SettingFields.uiLang.Value ~= v, app.SettingFields.uiLang.Value = v; end
            if v ~= slc.uiLang()
                if v == "en"
                    app.log("Display language: English. Press [↻ 開き直す / Restart] (top right) to reopen AnimatedSlide in English.");
                else
                    app.log("画面の言語: 日本語。右上の［↻ Restart］を押すと日本語で開き直します。");
                end
            end
        end

        function restartApp(app)
            % 選んだ言語で開き直す。今の状態 (設定・PDF・出力先) を仮のプロジェクトに書き、新しいアプリで読み込む
            app.commitText(); app.commitDirectives();
            if app.Dirty && ~app.fromSource()
                a = uiconfirm(app.Fig, tr("台本に未保存の変更があります。保存しますか?"), tr("↻ 開き直す"), ...
                    Options=tr(["保存する", "保存しない", "やめる"]), DefaultOption=1, CancelOption=3);
                if a == tr("やめる"), return; end
                if a == tr("保存する"), app.onSaveScript(); end
            end
            tmp = string(tempname) + "_animatedslide.json";
            asl.saveProject(tmp, app.Cfg);
            pos = app.Fig.Position;
            app.Fig.Visible = "off";
            try
                AnimatedSlideApp(Project=tmp, Position=pos, SavedCfg=app.SavedCfg);
            catch err                                      % 開き直せなかったら、今の窓を戻す (見えない窓が残らないように)
                app.Fig.Visible = "on";
                if isfile(tmp), delete(tmp); end
                uialert(app.Fig, err.message, tr("↻ 開き直す"));
                return
            end
            delete(app);
            if isfile(tmp), delete(tmp); end
        end

        function onOpenProject(app)
            [f, p] = uigetfile({"*_project.json;*.json", tr("プロジェクト")}, tr("プロジェクト"));
            figure(app.Fig);
            if isequal(f, 0), return; end
            app.Cfg = asl.loadProject(fullfile(p, f));
            if strlength(app.Cfg.pdfFile) > 0 && isfile(app.Cfg.pdfFile), app.setPdf(app.Cfg.pdfFile); else, app.refreshAll(); end
            app.SavedCfg = string(jsonencode(app.Cfg));
            app.log(tr("プロジェクトを読みました: ") + fullfile(p, f));
        end

        function onSaveProject(app)
            if strlength(app.Cfg.pdfFile) == 0, app.log(tr("先に PDF を選んでください。")); return; end
            [d, n] = fileparts(app.Cfg.pdfFile);
            f = fullfile(d, n + "_project.json");
            asl.saveProject(f, app.Cfg);
            app.SavedCfg = string(jsonencode(app.Cfg));
            app.log(tr("プロジェクトを保存しました: ") + f);
        end

        function onClose(app)
            % 保存していない台本とプロジェクト (設定) があれば、保存するか聞いてから閉じる (プロジェクトは 0.33.0)
            % 確かめの途中でエラーになっても閉じられるように、それぞれ別に確かめ、分からなければ「変更あり」として聞く
            % (前は設定の比べ方の誤りで、［終了］・× で閉じられないことがあった。0.34.0)
            try
                if isvalid(app.Fig) && app.Ready
                    app.commitText(); app.commitDirectives();
                end
            catch e
                app.log(tr("セリフ・@ 行の欄を取り込めませんでした: ") + e.message);
            end
            scriptDirty = app.Dirty && ~app.fromSource();
            try
                % 文字列として比べる (jsonencode は char。char どうしの ~= は 1 字ずつ比べ、長さが違うとエラーになった)
                projDirty = strlength(app.Cfg.pdfFile) > 0 && isfile(app.Cfg.pdfFile) && string(jsonencode(app.Cfg)) ~= string(app.SavedCfg);
            catch
                projDirty = strlength(app.Cfg.pdfFile) > 0;
            end
            if scriptDirty || projDirty
                what = strings(0, 1);
                if scriptDirty, what(end+1) = tr("台本 (セリフと @ 行)"); end
                if projDirty, what(end+1) = tr("プロジェクト (設定・登場する人など)"); end
                a = uiconfirm(app.Fig, tr("保存していない変更があります: ") + strjoin(what, tr("、")) + newline + tr("保存しますか?"), "AnimatedSlide", ...
                    Options=tr(["保存して閉じる", "保存せずに閉じる", "やめる"]), DefaultOption=1, CancelOption=3);
                switch a
                    case tr("保存して閉じる")
                        if scriptDirty, app.onSaveScript(); if app.Dirty, return; end, end   % 名前を付けて保存をやめたら閉じない
                        if projDirty, app.onSaveProject(); end
                    case tr("やめる"), return
                end
            end
            app.closePresenter();
            delete(app);
        end

        function closePresenter(app)
            if ~isempty(app.Presenter) && isvalid(app.Presenter), app.Presenter.close(); end
            app.Presenter = [];
            app.updateEnables();
        end
    end

    %% ===== 処理 =====
    methods (Access = private)
        function runStep(app, fcn)
            if app.Busy, return; end
            app.confirmLivePlugins();                     % MATLAB のコードを含むプラグインは、初めて使う前に確認する
            app.Busy = true; app.updateEnables();
            c = onCleanup(@() app.endStep());
            dlg = uiprogressdlg(app.Fig, Title="AnimatedSlide", Message=tr("処理中…"), Indeterminate="on", Cancelable="off");
            d = onCleanup(@() close(dlg));
            try
                fcn(dlg);
            catch e
                app.log(tr("エラー: ") + e.message);
                uialert(app.Fig, e.message, tr("エラー"));
            end
        end

        function endStep(app)
            app.Busy = false; app.updateEnables();
        end

        function doImages(app, dlg)
            if strlength(app.Cfg.pdfFile) == 0, error(tr("PDF を選んでください。")); end
            dlg.Message = tr("スライドを画像にしています…");
            [app.Imgs, m] = slc.pdfToImages(app.Cfg.pdfFile, fullfile(app.Cfg.outDir, "slides"), app.Cfg);
            if strlength(m) > 0, app.log(m); end
            app.log(sprintf(tr("画像化: %d 枚 → %s"), numel(app.Imgs), fullfile(app.Cfg.outDir, "slides")));
            app.Exported = false;
            app.refreshSlide();
        end

        function doExport(app, dlg)
            if strlength(app.Cfg.pdfFile) == 0, error(tr("PDF を選んでください。")); end
            app.commitText();
            if app.Dirty && strlength(app.Cfg.scriptFile) > 0, app.onSaveScript(); end
            viewerDir = fullfile(app.Cfg.outDir, "viewer");
            dlg.Indeterminate = "off";
            [app.Timeline, msgs] = asl.exportViewer(app.Cfg, app.S, app.T, viewerDir, ...
                Progress=@(k, n, what) progress(dlg, k, n, what), Imgs=app.Imgs);
            n = pdfinfo(app.Cfg.pdfFile).NumPages;
            app.Imgs = string(fullfile(app.Cfg.outDir, "slides", compose("slide%02d.png", (1:n)')));
            for m = msgs', app.log(tr("注意: ") + m); end
            app.Exported = true;
            app.log(sprintf(tr("書き出しました: %s (%d 枚、段階 %d)"), viewerDir, numel(app.Timeline.slides), ...
                sum(cellfun(@(s) s.nSteps, app.Timeline.slides))));
            app.refreshSlide();
            if ~isempty(app.Presenter) && isvalid(app.Presenter) && app.Presenter.isOpen()
                app.Presenter.reload();
            end
        end

        function doDistribute(app, dlg)
            % MATLAB なしで開ける 3 つの形を <outDir>/dist/ に書く
            if ~app.Exported || isempty(app.Timeline), app.doExport(dlg); end
            viewerDir = fullfile(app.Cfg.outDir, "viewer");
            [name, title] = asl.distName(app.Cfg);                   % 設定の［題名］(空なら PDF の名前)
            distDir = fullfile(app.Cfg.outDir, "dist");
            dlg.Indeterminate = "on"; dlg.Message = tr("配布用に書き出しています…");
            c = app.Cfg;                                               % どれを作るかは設定の「記録と配布」
            setenv("ASL_FFMPEG", asl.getf(c, "ffmpeg", "ffmpeg"));   % MP3 化の ffmpeg (設定の「道具」)
            if ~(c.distAslpres || c.distFolder || c.distSingle)
                error(tr("設定の「記録と配布」で、作るもの (.aslpres / フォルダ / 1 ファイルの HTML) を 1 つ以上選んでください。"));
            end
            made = strings(0, 1);                                      % 署名を付けるもの (ファイルの形だけ)
            if c.distAslpres
                pk = asl.exportPackage(viewerDir, fullfile(distDir, name + ".aslpres"), Title=title);
                app.log(sprintf(tr("  %s  (%.1f MB) … コンテンツファイル。専用ビューワー (AnimatedSlideViewer)・PWA・AnimatedSlideApp で開く"), pk, dir(pk).bytes / 1e6));
                made(end + 1) = pk;
            end
            if c.distFolder
                web = asl.exportStandalone(viewerDir, fullfile(distDir, name + "_web"), Title=title);
                app.log("  " + web + tr(" … ブラウザで開く (フォルダごと配る。index.html をダブルクリック)"));
            end
            if c.distSingle
                pass = "";
                if asl.getf(c, "distLock", false)
                    pass = app.askViewPassphrase();
                    if strlength(pass) == 0, app.log(tr("  1 ファイルの HTML は作りませんでした (合言葉を決めなかったため)")); end
                end
                if ~asl.getf(c, "distLock", false) || strlength(pass) > 0
                    one = asl.exportStandalone(viewerDir, fullfile(distDir, name + ".html"), Single=true, Title=title, Mp3=c.distMp3, Passphrase=pass);
                    pass = ""; %#ok<NASGU> 合言葉はすぐ忘れる
                    made(end + 1) = one;
                    if asl.getf(c, "distLock", false)
                        app.log(sprintf(tr("  %s  (%.1f MB) … 1 ファイルの HTML (閲覧用の合言葉つき。合言葉は別の経路で伝えてください)"), one, dir(one).bytes / 1e6));
                    else
                        app.log(sprintf(tr("  %s  (%.1f MB) … 1 ファイルの HTML (メールや LMS で配る)"), one, dir(one).bytes / 1e6));
                    end
                end
            end
            app.signOutputs(made);
            app.log(tr("配布用に書き出しました: ") + distDir);
        end

        function pass = askViewPassphrase(app)
            % 閲覧用の合言葉を 2 回聞く (8 文字以上)。"" ならやめた。合言葉はどこにも保存しない
            while true
                pass = slc.askPassphrase(app.Fig, tr("1 ファイルの HTML に付ける閲覧用の合言葉を決めてください (8 文字以上。忘れると誰も開けません)"), ...
                    Confirm=true, Title=tr("閲覧用の合言葉"));
                if strlength(pass) == 0 || strlength(pass) >= 8, return; end
                uialert(app.Fig, tr("合言葉は 8 文字以上にしてください"), tr("閲覧用の合言葉"), Icon="warning");
            end
        end

        function doVoicedSlide(app, dlg)
            % VoicedSlide で動画にする材料を <outDir>/voicedslide/ に (asl.exportForVoicedSlide。VoicedSlide は変えない)
            if app.Dirty && ~app.fromSource()
                error(tr("台本が保存されていません。［台本を保存］してから、もう一度押してください。"));
            end
            dlg.Indeterminate = "on"; dlg.Message = tr("VoicedSlide 用に書き出しています…");
            [proj, msgs] = asl.exportForVoicedSlide(app.Cfg);
            for m = msgs', app.log("  " + m); end
            app.log(tr("VoicedSlide 用に書き出しました: ") + proj);
            app.log(tr("  VoicedSlide の［プロジェクトを開く…］でこのファイルを開くと、セリフ・指し棒・声・字幕の動画を作れます (キャラクターは入りません。キャラクター入りの動画は［🎬 発表を録画する］)"));
        end

        function onRecord(app)
            % 録画の間は発表窓の範囲の画面を写し続けるので、始める前に知らせて確かめる
            if app.Busy, return; end
            lead = tr("メインの声 (音声合成) で最後まで読みながら、発表窓の画面を録画します (設定の［メインの声］は変わりません)。数分かかります。");
            if app.Cfg.mainVoice == "takes", lead = tr("VoicedSlide で吹き込んだメインの声を流して最後まで自動で進めながら、発表窓の画面を録画します (吹き込みの無いスライドは、キャラクターが合成の声で読みます)。数分かかります。"); end   % 選んだ［セリフを読む人］どおりに (asl.makeVideo)
            msg = [lead; ""; ...
                "・" + tr("録画の間、発表窓の上にほかの窓を重ねないでください (重ねた窓も写ります)。"); ...
                "・" + tr("ほかの作業はできます。発表窓にはキーもクリックも効きません。"); ...
                "・" + tr("進み具合は「録画中」の小さな窓に出ます。止めるには、その窓の［■ 録画を止める］か、発表窓で Esc。途中で止めても、そこまでの動画ができます。")];
            a = uiconfirm(app.Fig, strjoin(msg, newline), tr("発表を録画する"), Options=[tr("録画を始める"), tr("やめる")], ...
                DefaultOption=1, CancelOption=2, Icon="info");
            if a ~= tr("録画を始める"), return; end
            app.runStep(@app.doRecord);
        end

        function doRecord(app, dlg)
            % 代理モードで最後まで自動で上演し、画面を録って MP4 に (asl.makeVideo。設定は変えない。大きさなどは設定の「記録と配布」)
            if strlength(app.Cfg.pdfFile) == 0, error(tr("PDF を選んでください。")); end
            app.commitText();
            if app.Dirty && strlength(app.Cfg.scriptFile) > 0, app.onSaveScript(); end
            name = asl.distName(app.Cfg);
            dlg.Indeterminate = "off";
            app.log(tr("録画を始めます: ") + fullfile(app.Cfg.outDir, name + ".mp4"));
            drawnow;
            [mp4, html, msgs] = asl.makeVideo(app.Cfg, app.S, app.T, Imgs=app.Imgs, Progress=@(k, n, what) ...
                recordProgress(dlg, k, n, what));
            for m = msgs', app.log(tr("注意: ") + m); end
            app.log(sprintf(tr("録画しました: %s (%.1f MB)"), mp4, dir(mp4).bytes / 1e6));
            if strlength(html) > 0
                app.log(sprintf(tr("  %s  (%.1f MB) … 代理モードの 1 ファイルの HTML (ダブルクリックでキャラクターが読む)"), html, dir(html).bytes / 1e6));
            end
            app.signOutputs([string(mp4); string(html)]);
        end

        function doPresent(app, dlg)
            if ~app.Exported, app.doExport(dlg); end
            viewerDir = fullfile(app.Cfg.outDir, "viewer");
            if ~isempty(app.Presenter) && isvalid(app.Presenter) && app.Presenter.isOpen()
                app.Presenter.open(); return
            end
            dlg.Message = tr("発表窓を開いています…");
            app.Presenter = asl.Presenter(viewerDir, app.Cfg, OnEvent=@(name, data) app.onPresenterEvent(name, data));
            app.log(tr("発表窓を開きました。→ / Space で送ります。F で全画面、Esc で全画面をやめます。"));
        end

        function onPresenterEvent(app, name, data)
            switch name
                case "key"
                    if isfield(data, "slide") && isvalid(app.Fig)
                        app.StatusLabel.Text = sprintf(tr("発表中: スライド %d / 段階 %d"), data.slide, data.step);
                    end
                case "ready"
                    app.updateEnables();
                case "plugin"                           % クイズの答え (番号と正誤だけ。plugins/quiz)
                    if isfield(data, "id") && string(data.id) == "quiz" && isfield(data, "name") && string(data.name) == "answer" && isvalid(app.Fig)
                        a = data.data;
                        if isempty(a.correct), r = tr("アンケート"); elseif a.correct, r = tr("正解"); else, r = tr("不正解"); end
                        if a.auto, r = tr("答えを見せた (代理モード)"); end
                        app.log(sprintf(tr("クイズ %s: %d 番 (%s、%.1f 秒)"), string(a.quiz), a.choice, r, a.sec));
                    end
            end
        end

        %% ----- 相棒 (chat と音声認識) -----
        function toggleCompanion(app)
            if ~isempty(app.Companion) && isvalid(app.Companion)
                app.stopCompanion(); return
            end
            app.startCompanion();
        end

        function startCompanion(app)
            tl = [];
            if ~isempty(app.Presenter) && isvalid(app.Presenter), tl = app.Presenter.Timeline;
            elseif ~isempty(app.Timeline), tl = app.Timeline;
            else
                f = fullfile(app.Cfg.outDir, "viewer", "timeline.json");     % 書き出してあれば、それを手がかりにする
                if isfile(f), try, tl = jsondecode(asl.readText(f)); catch, end, end
            end
            name = "";
            if strlength(asl.roleChar(app.Cfg)) > 0
                try, c = asl.loadCharacter(asl.roleChar(app.Cfg)); name = string(c.name); catch, end
            end
            app.Companion = asl.Companion(app.Cfg, Presenter=app.Presenter, Timeline=tl, CharName=name);
            app.Companion.OnStatus = @(m) app.setChatStatus(m);
            app.Companion.OnReply = @(t, ~) app.onCompanionReply(t);
            app.Companion.OnHeard = @(t) app.onCompanionHeard(t);
            if strlength(app.Companion.Model) == 0
                app.log(tr("Ollama のモデルが見つかりません (ollama serve を起動し、ollama pull qwen2.5:7b などで入れてください)。"));
            else
                app.log(tr("相棒を始めました (モデル: ") + app.Companion.Model + tr(", 声: ") + app.Companion.VoiceTool + ")。");
            end
            app.Btn.chatStart.Text = tr("相棒をやめる");
            app.startTicker();
            app.updateEnables();
        end

        function stopCompanion(app)
            app.stopMic();
            if ~isempty(app.Companion) && isvalid(app.Companion), delete(app.Companion); end
            app.Companion = [];
            if isfield(app.Btn, "chatStart") && isgraphics(app.Btn.chatStart) && isvalid(app.Btn.chatStart)
                app.Btn.chatStart.Text = tr("相棒を始める");
            end
            app.setChatStatus("");
            app.stopTicker();
            app.updateEnables();
        end

        function startTicker(app)
            if ~isempty(app.Ticker) && isvalid(app.Ticker), return; end
            old = timerfind(Tag="aslTick");          % 前のアプリの残りがあれば止める (clear したときなど)
            if ~isempty(old), stop(old); delete(old); end
            app.Ticker = timer(Period=0.1, ExecutionMode="fixedSpacing", BusyMode="drop", Tag="aslTick", ...
                TimerFcn=@(~, ~) app.onTick(), ErrorFcn=@(~, e) app.log(tr("相棒: ") + e.Data.message));
            start(app.Ticker);
        end

        function stopTicker(app)
            if isempty(app.Ticker), return; end
            try, stop(app.Ticker); delete(app.Ticker); catch, end
            app.Ticker = [];
        end

        function onTick(app)
            if ~isempty(app.Companion) && isvalid(app.Companion)
                try                                            % timer の中のエラーで timer が止まらないように (止まると相棒が黙ったままになる)
                    if ~isempty(app.Presenter) && isvalid(app.Presenter) && app.Presenter.isOpen()
                        app.Companion.setSlide(app.Presenter.Slide);
                    end
                    app.Companion.tick();
                catch err
                    app.log(tr("相棒: ") + err.message);
                end
            end
        end

        function onChatSend(app, text)
            text = strtrim(text);
            if strlength(text) == 0, return; end
            if isempty(app.Companion) || ~isvalid(app.Companion), app.startCompanion(); end
            app.ChatInput.Value = "";
            app.addChat(tr("あなた"), text);
            app.Companion.ask(text);
        end

        function onCompanionReply(app, text)
            app.addChat(app.Companion.CharName, text);
            if app.Cfg.companionLogText, app.log(app.Companion.CharName + ": " + text); end     % 既定は本文をログに出さない
        end

        function onCompanionHeard(app, text)
            % 発表者の声の文字起こし。本文は相棒のタブにだけ出す。設定で望んだときだけログとファイルに (PC の中だけ)
            app.addChat(tr("発表者 (音声)"), text);
            if app.Cfg.companionLogText, app.log(tr("発表者 (音声)") + ": " + text); end
            if app.Cfg.companionSaveTranscript && strlength(app.Cfg.outDir) > 0
                try
                    if ~isfolder(app.Cfg.outDir), mkdir(app.Cfg.outDir); end
                    f = fullfile(app.Cfg.outDir, "transcript_" + string(datetime("now", Format="yyyyMMdd")) + ".txt");
                    fid = fopen(f, "a", "n", "UTF-8");
                    fprintf(fid, "%s\t%s\n", string(datetime("now", Format="HH:mm:ss")), text);
                    fclose(fid);
                catch
                end
            end
        end

        function addChat(app, who, text)
            if isempty(app.ChatLog) || ~isvalid(app.ChatLog), return; end
            old = app.ChatLog.Value;
            if isequal(old, {''}), old = {}; end
            app.ChatLog.Value = [old; cellstr(who + ": " + text)];
            scroll(app.ChatLog, "bottom");
            drawnow limitrate
        end

        function setChatStatus(app, msg)
            if ~isempty(app.ChatStatus) && isgraphics(app.ChatStatus) && isvalid(app.ChatStatus)
                app.ChatStatus.Text = msg; drawnow limitrate
            end
        end

        function toggleMic(app)
            if ~isempty(app.Mic) && isvalid(app.Mic), app.stopMic(); return; end
            if isempty(app.Companion) || ~isvalid(app.Companion), app.startCompanion(); end
            if ~slc.hasSoundInput()
                a = uiconfirm(app.Fig, tr("この PC ではマイクが見つかりません。それでも聞き始めますか?"), "AnimatedSlide", ...
                    Options=tr(["やめる", "それでも聞く"]), DefaultOption=1, CancelOption=1);
                if a == tr("やめる"), return; end
            end
            app.Mic = asl.MicListener(app.micId(), OnChunk=@(y, fs) app.onMicChunk(y, fs), OnLevel=@(db, sp) app.onMicLevel(db, sp));
            app.Mic.PauseSec = app.Cfg.companionPauseSec;             % 設定の「相棒 (chat)」
            app.Mic.MaxSec = app.Cfg.companionChunkMaxSec;
            app.Mic.start();
            app.Btn.micStart.Text = tr("■ マイクをやめる");
            app.log(tr("マイクを聞き始めました (話し終えると文字起こしします。PC の中だけで処理します)。"));
        end

        function stopMic(app)
            if ~isempty(app.Mic) && isvalid(app.Mic), app.Mic.stop(); delete(app.Mic); end
            app.Mic = [];
            if isfield(app.Btn, "micStart") && isgraphics(app.Btn.micStart) && isvalid(app.Btn.micStart)
                app.Btn.micStart.Text = tr("🎙 マイクを聞き始める");
            end
            if ~isempty(app.MicLevel) && isgraphics(app.MicLevel) && isvalid(app.MicLevel), app.MicLevel.Value = -60; end
            if ~isempty(app.MicLabel) && isgraphics(app.MicLabel) && isvalid(app.MicLabel), app.MicLabel.Text = ""; end
        end

        function onMicChoose(app, v)
            % 使うマイクを選んだ (相棒のタブか設定タブ): 両方の欄をそろえ、聞いている最中なら新しいマイクで聞き直す
            app.Cfg.micName = v;
            hs = {app.MicDrop};
            if isfield(app.SettingFields, "micName"), hs{end+1} = app.SettingFields.micName; end
            for h = hs
                d = h{1};
                if ~isempty(d) && isvalid(d) && ~strcmp(d.Value, char(v))
                    if ~ismember(v, string(d.ItemsData)), app.fillMics(d); end
                    d.Value = char(v);
                end
            end
            if ~isempty(app.Mic) && isvalid(app.Mic)
                app.stopMic(); app.toggleMic();
                app.log(tr("マイクを切り替えて聞き直しています。"));
            end
        end

        function onMicChunk(app, y, fs)
            if ~isempty(app.Companion) && isvalid(app.Companion), app.Companion.hearAudio(y, fs); end
        end

        function onMicLevel(app, db, speaking)
            if isempty(app.MicLevel) || ~isvalid(app.MicLevel), return; end
            app.MicLevel.Value = max(-60, min(0, db));
            if speaking, app.MicLabel.Text = tr("話しています"); else, app.MicLabel.Text = tr("静か"); end
        end

        function id = micId(app)
            id = -1;
            if ~isfield(app.Cfg, "micName") || strlength(app.Cfg.micName) == 0, return; end
            try
                % 名前で探して、その機器の ID を使う (一覧の 1 番目はシステムの既定 = ID -1 なので、順番 - 1 は 1 つずれる。
                % 前はそうしていて、選んだのと別のマイクで録るか「指定されたデバイスが見つかりません」になった)
                [~, ids, keys] = slc.micDevices();
                i = find(keys == app.Cfg.micName, 1);
                if ~isempty(i), id = ids(i); end
            catch
            end
        end

        function checkEnv(app)
            try
                [st, ~] = system(ternary(ispc, "where pdftoppm", "which pdftoppm"));
                if st ~= 0 && app.Cfg.converter == "pdftoppm"
                    app.log(tr("pdftoppm が見つかりません (設定で Photoshop に変えるか、Poppler を入れてください)。"));
                end
                if ~ispc && app.Cfg.converter == "photoshop"
                    app.Cfg.converter = "pdftoppm";
                    if isfield(app.SettingFields, "converter"), app.SettingFields.converter.Value = 'pdftoppm'; end
                end
            catch
            end
        end
    end
end

function T = emptyDirectives()
T = table(zeros(0, 1), zeros(0, 1), strings(0, 1), cell(0, 1), cell(0, 1), strings(0, 1), ...
    VariableNames=["slide", "order", "kind", "pos", "args", "raw"]);
end

function progress(dlg, k, n, what)
dlg.Message = what;
if n > 0, dlg.Value = min(1, k / n); end
end

function deleteIfFile(f)
if isfile(f), delete(f); end
end

function writeText(f, lines)
fid = fopen(f, "w", "n", "UTF-8");
c = onCleanup(@() fclose(fid));
fprintf(fid, "%s\n", lines);
end

function v = ternary(c, a, b)
if c, v = a; else, v = b; end
end

function s = tr(s)
% 画面の文を画面の言語に (asl.tr。日本語 / English)
s = asl.tr(s);
end

function s = roleLabel(role)
if role == "main", s = tr("メイン"); else, s = tr("サブ"); end
end

function c = ojtVoiceItems()
% 設定の［Open JTalk の声］の選択肢 {表示, 値} (SlideCore の一覧)
[ids, labels] = slc.ojtVoices();
c = {labels, ids};
end

function c = kokoroVoiceItems()
% 設定の［Kokoro の声］の選択肢 {表示, 値} (SlideCore の一覧)
[ids, labels] = slc.kokoroVoices();
c = {labels, ids};
end

function recordProgress(dlg, k, n, what)
% 録画の前の書き出しの経過 (録画そのものは数分かかる)
if ~isvalid(dlg), return; end
dlg.Value = min(1, k / max(n, 1));
dlg.Message = string(what) + " " + k + " / " + n + tr(" … このあと録画します (読み上げの実時間。発表窓をほかの窓で隠さないでください)");
end

function n = pluginSettingNames()
% 組み込みのプラグインの設定の名前 (asl.pluginSettings の見出し以外)
items = asl.pluginSettings();
n = string(items(:, 1));
n = n(strlength(n) > 0);
end
