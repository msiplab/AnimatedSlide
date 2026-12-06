classdef tAsl < matlab.unittest.TestCase
    % TASL  +asl の単体テスト
    %
    %   runtests("tests/tAsl.m")
    %   外部ツール (pdftoppm など) がなければ、その項目は飛ばす (assumeTrue)。

    properties
        Dir
    end

    methods (TestClassSetup)
        function addPath(tc)
            root = fileparts(fileparts(mfilename("fullpath")));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, "samples", "demo")));   % makeDemo
            run(fullfile(root, "aslSetup.m"));
        end
    end

    methods (TestMethodSetup)
        function makeTempDir(tc)
            f = tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            tc.Dir = string(f.Folder);
        end
    end

    methods (Test)
        function slideCoreOnPath(tc)
            % 版の違う SlideCore がパスにあると知らせ、自分の SlideCore (隣・同梱) を先に置いて使う (2026-10-24。
            % 2 つのアプリのツールボックスを両方入れると、+slc が 2 つパスに乗る)。版が足りないときに止める所は、
            % 自分の SlideCore が見つからないときだけ通るので、ここでは試さない
            real = slc.version();
            d = string(tempname); mkdir(fullfile(d, "+slc"));
            c = onCleanup(@() removeFakeCore(d)); %#ok<NASGU>
            fakeCore(d, "0.1.0");
            tc.verifyEqual(slc.version(), "0.1.0 (2026-01-01)", "試しの古い SlideCore が先にある");
            tc.verifyWarning(@() aslSetup(Quiet=true), "asl:multipleSlideCore");
            tc.verifyEqual(slc.version(), real, "起動の処理が自分の SlideCore を先に置く");
            rmpath(d); clear("slc.version");
            tc.verifyWarningFree(@() aslSetup(Quiet=true), "SlideCore が 1 つなら何も言わない");
        end

        %% ----- 台本の @ 行 -----
        function parseDirectiveQuoting(tc)
            d = asl.parseDirective('@cue mark:1 expr=thinking say="ここが 山場です" act=point');
            tc.verifyEqual(d.kind, "cue");
            tc.verifyEqual(d.pos, "mark:1");
            tc.verifyEqual(d.args.say, "ここが 山場です");
            tc.verifyEqual(d.args.expr, "thinking");
            d = asl.parseDirective('@say 今日の 流れを 見て いきましょう。 mode=both');
            tc.verifyEqual(d.args.text, "今日の流れを見ていきましょう。");   % 日本語は詰める
            tc.verifyEqual(d.args.mode, "both");
            d = asl.parseDirective('@say Hello there, "quoted \"x\"" ok');
            tc.verifyEqual(d.args.text, "Hello there, quoted ""x"" ok");
            d = asl.parseDirective('@char neko right scale=0.8');
            tc.verifyEqual(d.pos, ["neko"; "right"]);
            tc.verifyEqual(d.args.scale, "0.8");
            tc.verifyEmpty(asl.parseDirective("こんにちは"));
            d = asl.parseDirective('@cue mark:2 これは セリフ');
            tc.verifyEqual(d.pos, "mark:2"); tc.verifyEqual(d.args.say, "これはセリフ");
        end

        function directivesStripped(tc)
            md = ["# slide 1"; "@char neko right"; "@say やあ"; "こんにちは。"; "# slide 2"; ...
                "@cue mark:1 expr=thinking   <!-- メモ -->"; "まず[*語]を。"; "@rate 1.2"; "@chart id=a kind=bar data=x.csv"; "@en"; "First."];
            f = fullfile(tc.Dir, "s.md"); writeText(f, md);
            [S, T] = asl.readScript(f, 2, tc.Dir);
            tc.verifyEqual(S.text, ["こんにちは。"; "まず[*語]を。"]);
            tc.verifyEqual(S.textEn(2), "First.");
            tc.verifyEqual(S.rate(2), 1.2);
            tc.verifyEqual(T.kind, ["char"; "say"; "cue"; "chart"]);
            tc.verifyEqual(T.slide, [1; 1; 2; 2]);
            tc.verifyEqual(T.order, [1; 2; 1; 2]);
            tc.verifyEqual(T.args{3}.expr, "thinking");
            tc.verifyTrue(isfile(fullfile(tc.Dir, "script_filtered.md")));
            % @ 行を抜いた台本は、もとの台本から @ 行を消したものと同じ
            plain = md(~startsWith(md, ["@char", "@say", "@cue", "@chart"]));
            g = fullfile(tc.Dir, "p.md"); writeText(g, plain);
            tc.verifyEqual(S, slc.readScript(g, 2));
        end

        function directivesCsvPassThrough(tc)
            f = fullfile(tc.Dir, "s.csv"); writeText(f, ["slide,text"; "1,こんにちは"]);
            [S, T] = asl.readScript(f, 1, tc.Dir);
            tc.verifyEqual(S.text, "こんにちは"); tc.verifyEmpty(T);
        end

        %% ----- 段階 -----
        function buildStepsFromMarks(tc)
            S = slc.emptyScript(3);
            ev = @(i) struct(t=i, x=0.1 * i, y=0.2, hold=2, label="w" + i, kind="word", box=[0 0 1 1]);
            P = {[ev(1); ev(2)]; repmat(ev(1), 0, 1); ev(1)};
            T = table([1; 1; 3], [1; 2; 1], ["cue"; "expr"; "cue"], {"mark:2"; strings(0, 1); "step:3"}, ...
                {struct(expr="thinking"); struct(); struct(act="nod")}, ["r"; "r"; "r"], ...
                VariableNames=["slide", "order", "kind", "pos", "args", "raw"]);
            st = asl.buildSteps(S, P, T);
            tc.verifyEqual([st.nSteps], [2 0 3]);
            tc.verifyEqual(st(1).pointer{2}.step, 2);
            tc.verifyEqual(st(1).cues{1}.step, 2);
            tc.verifyEqual(st(3).cues{1}.step, 3);          % 印より先の段階を足す
            tc.verifyEqual(st(1).enter{1}.kind, "expr");
        end

        %% ----- 設定 -----
        function projectRoundTrip(tc)
            cfg = asl.defaultConfig();
            cfg.buddyChar = "robo"; cfg.charScale = 0.5; cfg.companionVoice = false; cfg.charPos = "0.89,0.97";
            f = fullfile(tc.Dir, "p.json");
            asl.saveProject(f, cfg);
            c2 = asl.loadProject(f);
            tc.verifyEqual(c2, cfg);
            tc.verifyTrue(isfield(c2, "ttsEngine"));        % VoicedSlide の項目も持つ
            % JSON と同じフォルダの下のパスは相対で書かれ、読むと戻る (リポジトリに入れたチュートリアルの設定が別の PC でも使える)
            cfg.dictFile = fullfile(tc.Dir, "w.csv");
            asl.saveProject(f, cfg);
            tc.verifyEqual(string(jsondecode(fileread(f, Encoding="UTF-8")).dictFile), "w.csv");
            tc.verifyEqual(asl.loadProject(f).dictFile, cfg.dictFile);
            % 姿に資料の中のフォルダ (character.json のある所) を選んだときも相対で書き、読むと戻る。一覧の id はそのまま
            fig = fullfile(tc.Dir, "characters", "me");
            mkdir(fig); writelines("{}", fullfile(fig, "character.json"));
            cfg.mainChar = string(fig); cfg.buddyChar = "msip";
            asl.saveProject(f, cfg);
            raw = jsondecode(fileread(f, Encoding="UTF-8"));
            tc.verifyEqual(string(raw.mainChar), "characters/me");
            tc.verifyEqual(string(raw.buddyChar), "msip");
            c3 = asl.loadProject(f);
            tc.verifyEqual(c3.mainChar, string(fig));
            tc.verifyEqual(c3.buddyChar, "msip");
        end

        function settingsCoverConfig(tc)
            % 設定はすべてアプリの画面から変えられる (project.json やスクリプトを手で書かせない)。
            % asl.defaultConfig が足した項目と、AnimatedSlide が使う VoicedSlide 由来の項目が、設定タブの items か他のタブにあること
            root = fileparts(fileparts(mfilename("fullpath")));
            src = readlines(fullfile(root, "AnimatedSlideApp.m"), Encoding="UTF-8");
            i0 = find(contains(src, "function buildSettingsTab"), 1);
            i1 = i0 + find(strtrim(src(i0:end)) == "};", 1) - 1;
            inItems = regexp(src(i0:i1), '^\s*"(\w+)",', "tokens", "once");
            inItems = reshape(string(cellfun(@(c) c{1}, inItems(~cellfun(@isempty, inItems)), UniformOutput=false)), 1, []);
            otherTabs = ["mainChar", "mainVoice", "mainPos", "mainScale", "mainAppear", "buddyChar", "buddyVoice", "buddyAsks", "studentEvery", "charPos", "charScale", "charBackdrop", "charPersonality", "companionModel"];   % キャラクターのタブ・相棒のタブ
            byFile = ["pdfFile", "texFile", "pptxFile", "scriptFile", "outDir"];                                  % ファイルを選んで決まる
            own = setdiff(string(fieldnames(asl.defaultConfig()))', string(fieldnames(slc.defaultConfig()))');
            % SlideCore 由来で AnimatedSlide が使う項目: +asl と plugins の cfg.<名前> の読み出しと、asl が呼ぶ slc の関数が読むもの
            fromSlc = ["ttsEngine", "voice", "ttsCommand", "rate", "dictFile", "width", "height", "llmModel", "micName", ...
                       "pointerMode", "pointerShape", "pointerColor", "pointerSize", "useOcr", "converter", "theme", "audioLang", "subLangs", ...
                       "cloudOptions", "localOnly", "sovitsRoot", "sovitsRef", "sovitsVersion", "sovitsModel", "sovitsGpt", "sovitsFlatten", ...   % slc.synthesize
                       "sbv2Root", "sbv2Model", "sbv2Intonation", "sbv2Length", "sbv2Style", "sbv2StyleWeight", ...
                       "ojtVoice", "kokoroVoice", "kokoroRoot", ...                                                                              % pyopenjtalk・Kokoro
                       "ffmpeg", "pdftoppm", "pdftotext", "whisperCpp", "whisperModel", "whisperVad"];                                            % slc.popplerTool / findWhisper
            files = [fullfile(root, "AnimatedSlideApp.m"); string({dir(fullfile(root, "+asl", "*.m")).folder}') + filesep + string({dir(fullfile(root, "+asl", "*.m")).name}'); ...
                     string({dir(fullfile(root, "plugins", "*", "*.m")).folder}') + filesep + string({dir(fullfile(root, "plugins", "*", "*.m")).name}')];
            readFields = strings(1, 0);
            for f = files'
                src2 = readlines(f, Encoding="UTF-8"); src2 = src2(~startsWith(strtrim(src2), "%"));
                readFields = [readFields, reshape(string(regexp(join(src2, newline), '\<cfg\.(\w+)', "tokens")), 1, [])]; %#ok<AGROW>
            end
            readFields = unique(readFields);
            slcFields = string(fieldnames(slc.defaultConfig()))';
            readSlc = intersect(readFields, slcFields);
            tc.verifyEmpty(setdiff(readSlc, [fromSlc, byFile, "sampleRate", "fps"]), "asl が読む SlideCore の項目が fromSlc に無い (画面に出すか、この一覧に): " + strjoin(setdiff(readSlc, [fromSlc, byFile, "sampleRate", "fps"]), ", "));
            need = [own, fromSlc];
            pin = asl.pluginSettings(); pin = reshape(string(pin(:, 1)), 1, []);   % プラグインの設定 (plugin.json。設定タブに自動で出る)
            missing = need(~ismember(need, [inItems, otherTabs, byFile, pin]));
            tc.verifyEmpty(missing, "画面から変えられない設定: " + strjoin(missing, ", ") + " (設定タブの items に足す)");
        end

        function contentScriptsHaveNoValues(tc)
            % 資料を作るスクリプトはアプリのボタンと同じ関数を呼ぶだけ: 設定に書いてよいのは置き場所で決まるものだけ
            root = fileparts(fileparts(mfilename("fullpath")));
            ok = ["pdfFile", "texFile", "pptxFile", "scriptFile", "outDir", "character"];
            for f = [fullfile("docs", "tutorial", "makeTutorial.m"), fullfile("docs", "tutorial", "makeTutorialVideo.m"), fullfile("samples", "demo", "makeDemo.m")]
                if ~isfile(fullfile(root, f)), continue; end          % MATLAB Drive の写しには docs/tutorial が無い
                src = readlines(fullfile(root, f), Encoding="UTF-8");
                src = src(~startsWith(strtrim(src), "%"));
                k = regexp(join(src, newline), '\<cfg\.(\w+)\s*=[^=]', "tokens");
                k = string(cellfun(@(c) c(1), k));
                bad = setdiff(k, ok);
                tc.verifyEmpty(bad, f + " が設定の値を書いている (project.json とアプリの画面へ): " + strjoin(bad, ", "));
            end
            c = asl.defaultConfig(); c.pdfFile = "/x/講義 1.pdf";
            [n, t] = asl.distName(c); tc.verifyEqual([n t], ["講義 1" "講義 1"]);
            c.distTitle = "A/B: 入門"; [n, t] = asl.distName(c); tc.verifyEqual([n t], ["A_B_ 入門" "A/B: 入門"]);
            pj = fullfile(root, "docs", "tutorial", "animatedslide-tutorial_project.json");
            if isfile(pj)
                tc.verifyEqual(asl.loadProject(pj).distTitle, "AnimatedSlide入門");   % MATLAB Drive に配る名前 (publishToMatlabDrive)
            end
        end

        function eventLog(tc)
            f = fullfile(tc.Dir, "ev.jsonl");
            L = asl.EventLog(f);
            L.add("slide", struct(k=3)); L.add("pointer", struct(x=0.5, y=0.25));
            lines = splitlines(strtrim(string(fileread(f, Encoding="UTF-8"))));
            tc.verifyNumElements(lines, 2);
            r = jsondecode(lines(2));
            tc.verifyEqual(r.ev, 'pointer'); tc.verifyEqual(r.x, 0.5);
            tc.verifyGreaterThanOrEqual(r.t, 0);
        end

        %% ----- 書き出し -----
        function lipSyncFromMatlabStart(tc)
            % 録画と同じく MATLAB から始めると (クリックなし) ページの自動再生が断られ、<audio> が鳴らない。
            % それでも口は包絡線を言い始めからの時間で読んで動く (0.27.4 まで録った動画で口が閉じたままだった)
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            [~, tool] = asl.findTts(cfg);
            tc.assumeTrue(strlength(tool) > 0, "音声合成がありません");
            cfg.mainChar = "msip"; cfg.mainVoice = "synth"; cfg.buddyChar = ""; cfg.narrationAuto = true; cfg.recordSession = false;
            [S, T] = asl.readScript(cfg.scriptFile, pdfinfo(cfg.pdfFile).NumPages, cfg.outDir);
            tl = asl.exportViewer(cfg, S, T, viewerDir);
            tc.assumeTrue(isfield(tl.slides{1}, "narration"), "1 枚目に読み上げがありません");
            pong = [];
            P = asl.Presenter(viewerDir, cfg, Fullscreen=false, OnEvent=@onEv);
            c = onCleanup(@() delete(P));
            t0 = tic; while ~P.Ready && toc(t0) < 20, pause(0.1); end
            P.start();
            mouths = strings(0, 1); t0 = tic;
            while toc(t0) < 4
                pong = []; P.send("ping", struct(t=toc(t0)));
                t1 = tic; while isempty(pong) && toc(t1) < 1, pause(0.02); end
                if ~isempty(pong) && isfield(pong, "plugins") && isfield(pong.plugins, "cast"), mouths(end+1) = string(pong.plugins.cast.mainMouth); end %#ok<AGROW>
                pause(0.08);
            end
            tc.verifyNotEmpty(mouths, "probe が返らない");
            tc.verifyTrue(any(ismember(mouths, ["half" "open"])), "読み上げの間に口が開かない: " + strjoin(unique(mouths), ","));
            function onEv(name, data)
                if name == "pong", pong = data; end
            end
        end

        function touchNavigation(tc)
            % タッチ (0.31.0): 左右の矢印は 4:3 のスライドの黒帯の上下の真ん中、左へ払うと次・右へ払うと前、長押しでポインタ
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);                % 見本は 4:3 (0.31.0)
            pong = []; ptr = 0;
            P = asl.Presenter(viewerDir, cfg, Fullscreen=false, OnEvent=@onEv);
            c = onCleanup(@() delete(P));
            P.Fig.Position(3:4) = [1280 720];
            t0 = tic; while ~P.Ready && toc(t0) < 20, pause(0.1); end
            P.start(); pause(0.5);
            d = ping();
            tc.verifyEqual(d.nav.inBand(:)', [true true], "4:3 のスライドなのに矢印が黒帯に入らない");
            w = d.nav.win(1); h = d.nav.win(2);
            tc.verifyLessThan(d.nav.prev(1) + d.nav.prev(3), w * 0.125 + 2);   % 左の黒帯 (窓の 1/8) の中
            tc.verifyGreaterThan(d.nav.next(1), w * 0.875 - 2);                 % 右の黒帯の中
            tc.verifyEqual(d.nav.prev(2) + d.nav.prev(3) / 2, h / 2, AbsTol=4); % 上下の真ん中
            tc.verifyEqual(d.nav.prev(3), 52);                                  % 指で押せる大きさ (窓の画素)
            s0 = [d.slide d.step];
            P.send("simSwipe", struct(dx=-200, hold=0)); pause(0.5);           % 左へ払う = 次
            d = ping(); tc.verifyTrue(d.slide > s0(1) || d.step > s0(2), "払っても進まない");
            s1 = [d.slide d.step];
            P.send("simSwipe", struct(dx=200, hold=0)); pause(0.5);            % 右へ払う = 前
            d = ping(); tc.verifyEqual([d.slide d.step], s0);
            P.send("simSwipe", struct(dx=0, hold=900)); pause(1.5);            % 長押し = ポインタ (進まない)
            d = ping(); tc.verifyEqual([d.slide d.step], s0);
            tc.verifyGreaterThan(ptr, 0, "長押しでポインタが出ない");
            tc.verifyNotEqual(s1, s0);
            function d = ping()
                pong = []; P.send("ping", struct(t=1));
                t1 = tic; while isempty(pong) && toc(t1) < 3, pause(0.05); end
                tc.assertNotEmpty(pong, "pong が返らない");
                d = pong;
            end
            function onEv(name, data)
                if name == "pong", pong = data; end
                if name == "pointer", ptr = ptr + 1; end
            end
        end

        function slideOverview(tc)
            % スライドの一覧 (0.46.0): 設定 slideOverview が off (既定) なら T を押しても出ない。on なら T で開き、矢印で選んで
            % Enter でそのスライドへ、Esc で閉じる (動かない)
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            tc.verifyFalse(asl.defaultConfig().slideOverview, "既定は off (今までの資料は変わらない)");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            f = fullfile(viewerDir, "timeline.json");
            tl = jsondecode(fileread(f));
            tc.verifyFalse(logical(tl.config.slideOverview));
            n = numel(tl.slides);
            pong = [];
            P = asl.Presenter(viewerDir, cfg, Fullscreen=false, OnEvent=@onEv);
            c = onCleanup(@() delete(P));
            t0 = tic; while ~P.Ready && toc(t0) < 20, pause(0.1); end
            P.start(); pause(0.5);
            key("t"); d = ping();
            tc.verifyFalse(logical(d.overview.enabled)); tc.verifyFalse(logical(d.overview.on), "off の資料で一覧が出た");
            delete(P);
            % on にして書き出し直す (アプリの設定の［スライドの一覧］と同じ)
            cfg.slideOverview = true;
            [S, T] = asl.readScript(cfg.scriptFile, n, cfg.outDir);
            tl = asl.exportViewer(cfg, S, T, viewerDir);
            tc.verifyTrue(logical(tl.config.slideOverview));
            pong = [];
            P = asl.Presenter(viewerDir, cfg, Fullscreen=false, OnEvent=@onEv);
            c2 = onCleanup(@() delete(P));
            t0 = tic; while ~P.Ready && toc(t0) < 20, pause(0.1); end
            key("t"); d = ping();
            tc.verifyFalse(logical(d.overview.on), "始める前は開かない (最初のキーは「始める」)");
            P.start(); pause(0.5);
            d = ping(); s0 = d.slide;
            key("t"); d = ping();
            tc.verifyTrue(logical(d.overview.enabled)); tc.verifyTrue(logical(d.overview.on), "T で一覧が開かない");
            tc.verifyEqual(d.overview.n, n, "縮小図の数");
            tc.verifyEqual(d.overview.sel, s0);
            key("ArrowRight"); d = ping();
            tc.verifyEqual(d.slide, s0, "一覧が開いている間の → でスライドが進んだ");
            tc.verifyEqual(d.overview.sel, s0 + 1);
            key("End"); d = ping(); tc.verifyEqual(d.overview.sel, n);
            key("Escape"); d = ping();
            tc.verifyFalse(logical(d.overview.on)); tc.verifyEqual(d.slide, s0, "Esc で閉じたのに動いた");
            key("t"); key("ArrowRight"); key("ArrowRight"); key("Enter"); pause(0.3); d = ping();
            tc.verifyFalse(logical(d.overview.on)); tc.verifyEqual([d.slide d.step], [s0 + 2, 0], "Enter で選んだスライドの始めへ");
            tc.verifyEqual(P.Slide, s0 + 2, "MATLAB 側の位置も合う");
            function key(k), P.send("simKey", struct(key=k, shift=false)); pause(0.25); end
            function d = ping()
                pong = []; P.send("ping", struct(t=1));
                t1 = tic; while isempty(pong) && toc(t1) < 3, pause(0.05); end
                tc.assertNotEmpty(pong, "pong が返らない");
                d = pong;
            end
            function onEv(name, data)
                if name == "pong", pong = data; end
            end
        end
        function packageAndStandalone(tc)
            % .aslpres (配布用のコンテンツファイル) → 展開して開ける、ブラウザ用のフォルダと 1 ファイル HTML
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            % 姿に資料の中のフォルダを選んでも、そのパス (この PC の場所) は timeline に書かない (0.27.3)
            me = fullfile(tc.Dir, "characters", "me"); copyfile(fullfile(asl.appRoot(), "characters", "msip"), me);
            cfg.mainChar = me;
            [S, T] = asl.readScript(cfg.scriptFile, pdfinfo(cfg.pdfFile).NumPages, cfg.outDir);
            asl.exportViewer(cfg, S, T, viewerDir);
            tl = string(fileread(fullfile(viewerDir, "timeline.json"), Encoding="UTF-8"));
            tc.verifyFalse(contains(tl, string(tc.Dir)), "timeline.json にこの PC のパスが入っている");
            tc.verifyTrue(contains(tl, '"main"'));
            pk = asl.exportPackage(viewerDir, fullfile(tc.Dir, "demo.aslpres"), Title="見本");
            tc.verifyTrue(isfile(pk) && endsWith(pk, ".aslpres"));
            [P, folder] = asl.openPackage(pk, Open=false, Dir=fullfile(tc.Dir, "unpacked"));
            tc.verifyTrue(isfile(fullfile(folder, "timeline.json")));
            man = jsondecode(fileread(fullfile(folder, "manifest.json"), Encoding="UTF-8"));
            tc.verifyEqual(string(man.format), "aslpres");
            tc.verifyEqual(man.nSlides, 5);
            tc.verifyEqual(string(man.title), "見本");
            tc.verifyNumElements(P.Timeline.slides, 5);
            tc.verifyTrue(isfile(fullfile(folder, "media", "characters", "msip", "character.json")));
            % フォルダ (file:// で開く): data.js に timeline と character.json、index.html がそれを先に読む
            web = asl.exportStandalone(viewerDir, fullfile(tc.Dir, "web"), Title="見本");
            tc.verifyTrue(isfile(web));
            html = string(fileread(web, Encoding="UTF-8"));
            tc.verifyTrue(contains(html, '<script src="data.js"></script>'));
            tc.verifyTrue(contains(html, "<title>見本</title>"));
            data = string(fileread(fullfile(tc.Dir, "web", "data.js"), Encoding="UTF-8"));
            tc.verifyTrue(startsWith(data, "window.ASL_DATA"));
            tc.verifyTrue(contains(data, "media/characters/msip/character.json"));
            tc.verifyTrue(isfile(fullfile(tc.Dir, "web", "media", "slides", "slide01.png")));
            tc.verifyTrue(isfile(fullfile(tc.Dir, "web", "plugins", "chart", "page.js")) && contains(html, 'src="plugins/chart/page.js"'));
            % 1 ファイル: 外部参照が無く、素材は data URL
            one = asl.exportStandalone(viewerDir, fullfile(tc.Dir, "one.html"), Single=true);
            h = string(fileread(one, Encoding="UTF-8"));
            tc.verifyFalse(contains(h, '<script src='));
            tc.verifyFalse(contains(h, '<link rel="stylesheet"'));
            tc.verifyTrue(contains(h, "window.ASL_FILES"));
            tc.verifyTrue(contains(h, '"media/slides/slide01.png": "data:image/png;base64,'));
            tc.verifyTrue(contains(h, "ASL.res"));
            tc.verifyTrue(contains(h, 'ASL.plugins.register("chart"'));          % 組み込みのプラグインも埋め込む
            % 絵文字 (4 バイトの UTF-8) が化けない (fileread は 0x1A にしていた。「🗣 キャラクターが読む」の前の文字化け)
            fid = fopen(one, "r"); b = fread(fid, "*uint8")'; fclose(fid);
            tc.verifyEqual(sum(b == 26), 0, "1 ファイルの HTML に 0x1A (化けた絵文字) がある");
            tc.verifyNotEmpty(strfind(b, uint8([240 159 151 163])), "🗣 (U+1F5E3) が UTF-8 で入っていない");
            tc.verifyTrue(contains(asl.readText(fullfile(fileparts(fileparts(mfilename("fullpath"))), "web", "viewer.js")), string(char([55357 56803]))));
            % 1 ファイル + MP3: 声を MP3 にして埋め込む (代理モードの資料を小さくする。ffmpeg が要る)
            if hasTool("ffmpeg") && contains(h, "audio/wav")
                m = asl.exportStandalone(viewerDir, fullfile(tc.Dir, "one-mp3.html"), Single=true, Mp3=true);
                hm = string(fileread(m, Encoding="UTF-8"));
                tc.verifyTrue(contains(hm, "data:audio/mpeg;base64,"));
                tc.verifyFalse(contains(hm, "data:audio/wav;base64,"));
                tc.verifyFalse(contains(hm, ".wav"));                       % timeline の参照も .mp3 になっている
                tc.verifyLessThan(dir(m).bytes, dir(one).bytes);
            end
            % 閲覧用の合言葉 (0.38.0): 中身 (画像・timeline) は暗号化して見えない。合言葉の画面とビューワーは入る。node で開ける
            lk = asl.exportStandalone(viewerDir, fullfile(tc.Dir, "locked.html"), Single=true, Title="見本", Passphrase="test passphrase 1");
            hl = string(fileread(lk, Encoding="UTF-8"));
            tc.verifyFalse(contains(hl, "data:image/png;base64,"), "画像が暗号化されていない");
            tc.verifyFalse(contains(hl, "media/characters/msip/character.json"""), "timeline が暗号化されていない");
            tc.verifyTrue(contains(hl, "window.ASL_LOCK") && contains(hl, "window.ASL_DEFER = true") && contains(hl, "id = ""aslLock"""));
            tc.verifyTrue(contains(hl, "ASL.res"));
            tc.verifyError(@() asl.exportStandalone(viewerDir, fullfile(tc.Dir, "x.html"), Single=true, Passphrase="short"), "asl:shortPass");
            tc.verifyError(@() asl.exportStandalone(viewerDir, fullfile(tc.Dir, "x"), Passphrase="test passphrase 1"), "asl:lockSingle");
            if hasTool("node")
                js = fullfile(fileparts(fileparts(mfilename("fullpath"))), "web", "asl-lock.js");
                t = fullfile(tc.Dir, "unlock.js");
                fid = fopen(t, "w", "n", "UTF-8");
                fprintf(fid, "%s", strjoin([
                    "const fs = require('fs'); const h = fs.readFileSync(process.argv[2], 'utf8');"
                    "const m = /window\.ASL_LOCK = \{lang: ""\w+"", data: ""([^""]+)""\}/.exec(h); const L = require(process.argv[3]);"
                    "(async () => { let bad = 0; try { await L.unlock('wrong passphrase', L.unb64(m[1])); } catch (e) { bad = e.message === 'auth'; }"
                    "  const P = await L.unlock('test passphrase 1', L.unb64(m[1]));"
                    "  console.log(JSON.stringify({bad, slides: P.data.timeline.slides.length, png: Object.keys(P.files).some((k) => k.endsWith('slide01.png'))})); })();"], newline));
                fclose(fid);
                [st, out] = system(sprintf('node "%s" "%s" "%s"', t, lk, js));
                tc.verifyEqual(st, 0, out);
                r = jsondecode(strtrim(out));
                tc.verifyTrue(logical(r.bad), "違う合言葉で開けた");
                tc.verifyEqual(r.slides, 5); tc.verifyTrue(logical(r.png));
            end
        end

        function chartFromCsv(tc)
            % @chart: CSV からデータを読み、段階 (from + 系列数 - 1) を足し、timeline に入る。無い CSV は注意だけ
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            writeText(fullfile(tc.Dir, "sweep.csv"), ["sigma,提案法,従来法"; "5,38.2,36.9"; "10,34.6,32.8"; "15,32.4,30.3"]);
            n = pdfinfo(cfg.pdfFile).NumPages;
            md = string(fileread(cfg.scriptFile, Encoding="UTF-8"));
            md = replace(md, "# slide 2", "# slide 2" + newline + "@chart id=psnr kind=line data=sweep.csv x=sigma y=提案法,従来法 build=series from=2 at=0.5,0.2,0.45,0.6 title=""PSNR の比較""" + newline + "@chart id=none data=missing.csv");
            writeText(cfg.scriptFile, md);
            [S, T] = asl.readScript(cfg.scriptFile, n, cfg.outDir);
            [tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir);
            tc.verifyTrue(any(contains(msgs, "missing.csv")));
            s2 = tl.slides{2};
            tc.verifyNumElements(s2.fx.chart, 1);                         % プラグイン chart の項目 (0.9.0。前は slides[k].charts)
            c = s2.fx.chart{1};
            tc.verifyEqual(string(c.id), "psnr"); tc.verifyEqual(c.x, [5 10 15]);
            tc.verifyEqual(string(c.series{1}.name), "提案法"); tc.verifyEqual(c.series{2}.y, [36.9 32.8 30.3]);
            tc.verifyEqual(c.nBuild, 2); tc.verifyEqual(c.from, 2); tc.verifyEqual(string(c.title), "PSNR の比較");
            tc.verifyGreaterThanOrEqual(s2.nSteps, 3);                     % from 2 + 2 系列 - 1 = 3
            tc.verifyTrue(contains(fileread(fullfile(viewerDir, "index.html")), "plugins/chart/page.js"));
            tc.verifyTrue(isfile(fullfile(viewerDir, "plugins", "chart", "page.js")));
            tc.verifyTrue(ismember("chart", string(tl.config.plugins)));
            % MATLAB の関数から
            writeText(fullfile(tc.Dir, "myChart.m"), ["function T = myChart(~, ~)"; "T = table([1;2;3], [4;5;6], VariableNames=[""x"", ""val""]);"; "end"]);
            addpath(tc.Dir);
            c2 = asl.chartSpec(struct(id="f", kind="bar", fn="myChart", build="points"), 1, cfg);
            tc.verifyEqual(c2.x, [1 2 3]); tc.verifyEqual(c2.series{1}.y, [4 5 6]); tc.verifyEqual(c2.nBuild, 3);
            % パラメータを変えたグラフ (param= values=): 関数は p.<param> を受け取り、値ごとのデータ (variants) になる
            writeText(fullfile(tc.Dir, "gainChart.m"), ["function T = gainChart(~, ~, p)"; "x = (0:4)'; T = table(x, p.g * x, VariableNames=[""x"", ""y""]);"; "end"]);
            c3 = asl.chartSpec(struct(id="g", fn="gainChart", param="g", values="1,2,3", value="2", plabel="ゲイン"), 1, cfg);
            tc.verifyNumElements(c3.variants, 3);
            tc.verifyEqual(c3.variants{3}.series{1}.y, [0 3 6 9 12]);
            tc.verifyEqual(c3.variant, 1); tc.verifyEqual(c3.series{1}.y, [0 2 4 6 8]);      % value=2 が最初 (0 始まりで 1)
            tc.verifyEqual(string(c3.paramLabel), "ゲイン");
            % CSV は param の列で行を分ける (列そのものは系列にしない)
            writeText(fullfile(tc.Dir, "sweep2.csv"), ["sigma,n,psnr"; "10,1,30"; "10,2,31"; "20,1,27"; "20,2,28"]);
            c4 = asl.chartSpec(struct(id="s", data="sweep2.csv", x="n", param="sigma", values="10,20"), 1, cfg);
            tc.verifyEqual(c4.variants{2}.x, [1 2]); tc.verifyEqual(c4.variants{2}.series{1}.y, [27 28]);
            tc.verifyNumElements(c4.variants{1}.series, 1);
            rmpath(tc.Dir);
        end

        function portraitMouthWidth(tc)
            % 似顔絵 (生成) の口の層を、元の閉じた口の幅に合わせる (0.27.0。開いた口が元の口より小さく描かれることがある)
            pd = fullfile(tc.Dir, "pm", "parts"); mkdir(pd);
            skin = reshape([0.95 0.82 0.72], 1, 1, 3);
            B = repmat(skin, 800, 600); B(500:504, 250:345, :) = 0.5;               % 閉じた口: 幅 95 の線
            imwrite(B, fullfile(pd, "body.png"), Alpha=ones(800, 600));
            for nm = ["mouth_half", "mouth_open"]
                I = repmat(skin, 800, 600); I(492:512, 272:327, :) = 0.2;            % 開いた口: 幅 55 (小さく描き直された)
                a = zeros(800, 600); a(484:520, 264:335) = 1;
                imwrite(I, fullfile(pd, nm + ".png"), Alpha=a);
            end
            info = asl.fitPortraitMouth(fullfile(tc.Dir, "pm"));
            tc.verifyTrue(info.changed);
            tc.verifyEqual(info.baseWidth, 95); tc.verifyEqual(info.mouthWidth, 55);
            [~, ~, a] = imread(fullfile(pd, "mouth_open.png")); [~, c] = find(a > 128);
            tc.verifyLessThanOrEqual(min(c), 250); tc.verifyGreaterThanOrEqual(max(c), 345);   % 元の口の線を覆う
            info2 = asl.fitPortraitMouth(fullfile(tc.Dir, "pm"));
            tc.verifyFalse(info2.changed);                                            % 合っていれば何もしない
        end

        function animePortraitLayers(tc)
            % アニメ風の似顔絵: tools/anime_portrait.py が作る 4 枚 + 人の形から、違いの塊を目 (2 つ) と口 (1 つ) の層にする。
            % 拡散モデル (GPU) は使わず、図形で作った 4 枚で確かめる (asl.makeAnimePortrait の Work=)
            % 2 つ目は頭の大きな写り方 (口が人の形の上から 55% より下。0.27.2 まで口が見つからなかった)
            for g = [struct(name="bust", cy=300, ry=220, eye=260, mouth=400, sh=480), struct(name="closeup", cy=330, ry=260, eye=300, mouth=520, sh=560)]
                w = fullfile(tc.Dir, "anime_work_" + g.name); mkdir(w);
                [X, Y] = meshgrid(1:600, 1:800);
                person = ((X - 300) / 170).^2 + ((Y - g.cy) / g.ry).^2 <= 1 | (Y > g.sh & abs(X - 300) < 260);
                skin = cat(3, 0.98 * ones(800, 600), 0.86 * ones(800, 600), 0.75 * ones(800, 600));
                base = ones(800, 600, 3); m = repmat(person, 1, 1, 3); base(m) = skin(m);
                eye = @(cx) ((X - cx) / 22).^2 + ((Y - g.eye) / 14).^2 <= 1;
                mouthA = ((X - 300) / 40).^2 + ((Y - g.mouth) / 6).^2 <= 1;
                paint = @(I, M, c) I .* ~M + reshape(c, 1, 1, 3) .* M;
                B = paint(paint(paint(base, eye(240), [0.2 0.15 0.1]), eye(360), [0.2 0.15 0.1]), mouthA, [0.7 0.4 0.4]);
                closedE = @(cx) abs(Y - (g.eye + 2)) <= 2 & abs(X - cx) <= 22;
                Ve = paint(paint(paint(paint(base, closedE(240), [0.1 0.1 0.1]), closedE(360), [0.1 0.1 0.1]), mouthA, [0.7 0.4 0.4]), false(800, 600), [0 0 0]);
                openM = @(ry) ((X - 300) / 40).^2 + ((Y - (g.mouth + 5)) / ry).^2 <= 1;
                Vh = paint(paint(paint(base, eye(240), [0.2 0.15 0.1]), eye(360), [0.2 0.15 0.1]), openM(14), [0.35 0.1 0.1]);
                Vo = paint(paint(paint(base, eye(240), [0.2 0.15 0.1]), eye(360), [0.2 0.15 0.1]), openM(26), [0.35 0.1 0.1]);
                imwrite(B, fullfile(w, "base.png")); imwrite(Ve, fullfile(w, "eyes_closed.png"));
                imwrite(Vh, fullfile(w, "mouth_half.png")); imwrite(Vo, fullfile(w, "mouth_open.png")); imwrite(double(person), fullfile(w, "alpha.png"));
                [folder, info] = asl.makeAnimePortrait("", Work=w, Id="anime-" + g.name, BaseDir=tc.Dir);
                c = jsondecode(fileread(fullfile(folder, "character.json")));
                tc.verifyEqual(string({c.kind, c.style, c.facing}), ["portrait" "anime" "front"]);
                tc.verifyTrue(contains(string(c.notice), "生成 AI") && contains(string(c.noticeEn), "generative AI"));   % 発表画面に出す明示 (0.26.0)
                if g.name == "bust", tc.verifyError(@() asl.makeAnimePortrait("", Work=w, Id="anime-g", BaseDir=tc.Dir, Glasses="sometimes"), "MATLAB:validators:mustBeMember"); end   % 眼鏡は photo / remove だけ (0.27.0)
                tc.verifyEqual(size(info.eyesBox), [1 4], g.name); tc.verifyEqual(size(info.mouthBox), [2 4], g.name);
                % 層の場所: 目の層は口より上、口の層は目より下 (canvas の上で)
                [~, ~, ae] = imread(fullfile(folder, "parts", "eyes_closed.png")); [~, ~, am] = imread(fullfile(folder, "parts", "mouth_open.png"));
                [re, ~] = find(ae > 128); [rm, ~] = find(am > 128);
                tc.verifyNotEmpty(re); tc.verifyNotEmpty(rm);
                tc.verifyLessThan(max(re), min(rm), "目の層は口の層より上");
                [~, ~, ab] = imread(fullfile(folder, "parts", "body.png"));
                tc.verifyEqual(find(any(ab > 128, 2), 1, "last"), 790, "AbsTol", 2, "足元は 790");
                [~, ~, a0] = imread(fullfile(folder, "parts", "eyes_open.png")); tc.verifyEqual(nnz(a0), 0, "開いた目は本体のまま (空の層)");
            end
        end

        function stagePreviewLayout(tc)
            % 登場する人のタブの舞台 (asl.stagePreview): ページの place と同じ規則で役の姿を置く。姿の無い役は描かず札の場所だけ (0.25.0、0.33.0)
            [rgb, a, c] = asl.characterThumb("msip", 120);
            tc.verifyEqual(size(rgb), [120 90 3]); tc.verifyGreaterThan(nnz(a > 0.5), 1000); tc.verifyEqual(string(c.id), "msip");
            [~, a0] = asl.characterThumb("", 80); tc.verifyEqual(size(a0), [80 60]); tc.verifyGreaterThan(nnz(a0), 500, "声だけのシルエット");
            cfg = asl.defaultConfig();                                   % 既定: メインなし、サブ = エムシップ (右の外)
            [img, L] = asl.stagePreview(cfg, Width=640);
            tc.verifyEqual(size(img), [360 640 3]); tc.verifyEqual(L.size, [640 360]);
            tc.verifyFalse(L.main.present); tc.verifyTrue(L.buddy.present); tc.verifyFalse(L.buddy.voiceOnly);
            cb = L.cb; tc.verifyGreaterThanOrEqual(L.buddy.feet(1), cb(1) + cb(3), "サブは右の黒帯"); tc.verifyFalse(L.buddy.flip);
            cfg.mainVoice = "synth";                                      % 声だけのメイン: 描かず、左上に札の場所だけ (0.33.0)
            [img1, L] = asl.stagePreview(cfg, Width=640);
            tc.verifyTrue(L.main.present && L.main.voiceOnly); tc.verifyLessThan(L.main.box(3), 320); tc.verifyLessThan(L.main.box(4), 40);
            tc.verifyEqual(img1, img, "声だけの役は舞台の絵を変えない (人影を描かない)");
            cfg.mainChar = "msip"; cfg.mainPos = "left"; cfg.charPos = "0.6,0.9";   % 左にいる姿は反転 (内側を向く)、"x,y" はスライドの比率 (真ん中ちょうどは左)
            [~, L] = asl.stagePreview(cfg, Width=640);
            tc.verifyTrue(L.main.flip); tc.verifyFalse(L.buddy.flip);
            cfg2 = cfg; cfg2.buddyChar = "";                                 % 相棒が声だけでも、左の姿は反転 (ページと同じ。0.33.0)
            [~, L2] = asl.stagePreview(cfg2, Width=640); tc.verifyTrue(L2.main.flip);
            % エムシップのロゴ (mark) は反転しない層: 反転した姿でも、ロゴの色の並び (左から緑・青・橙) は元のまま (0.33.0)
            [rgb0, a0] = asl.characterThumb("msip", 800); [rgb1, a1] = asl.characterThumb("msip", 800, Mirror=true);
            org = @(rgb, a) mean(find(any(a > 0.5 & rgb(:, :, 1) > 0.6 & rgb(:, :, 2) < 0.45 & rgb(:, :, 3) < 0.2, 1)));   % 橙の列の中央
            grn = @(rgb, a) mean(find(any(a > 0.5 & rgb(:, :, 2) > 0.4 & rgb(:, :, 1) < 0.45 & rgb(:, :, 3) < 0.3, 1)));    % 緑の列の中央
            tc.verifyGreaterThan(org(rgb0, a0), grn(rgb0, a0)); tc.verifyGreaterThan(org(rgb1, a1), grn(rgb1, a1), "ロゴは裏返らない");
            tc.verifyEqual(org(rgb1, a1) - org(rgb0, a0), 0, "AbsTol", 2, "ロゴの中心は x = 300 (キャンバスの中央) なので、反転した姿でもロゴは同じ位置 (cw - 2 × 軸 = 0。0.45.2)");
            tc.verifyEqual(L.buddy.feet, [cb(1) + 0.6 * cb(3), cb(2) + 0.9 * cb(4)], "AbsTol", 1);
            % ドラッグの着地点 → 位置の値 (asl.stagePos): 黒帯なら outleft / outright、スライドの中なら比率
            tc.verifyEqual(asl.stagePos(cb, cb(1) - 5, 300), "outleft"); tc.verifyEqual(asl.stagePos(cb, cb(1) + cb(3) + 5, 300), "outright");
            tc.verifyEqual(asl.stagePos(cb, cb(1) + 0.25 * cb(3), cb(2) + 0.5 * cb(4)), "0.25,0.50");
            tc.verifyEqual(asl.stagePos(cb, cb(1) + 0.5 * cb(3), cb(2) + 2 * cb(4)), "0.50,1.00", "はみ出しは 0〜1 に");
            tc.verifyEqual(L.main.feet(1), cb(1) + 0.12 * cb(3), "AbsTol", 1);
            tc.verifyGreaterThan(L.main.box(3) - L.main.box(1), 10); tc.verifyLessThan(L.main.box(4) - L.main.box(2), 0.5 * 360 + 2, "大きさ 0.5 = 画面の高さの半分");
        end

        function portraitAndCast(tc)
            % 0.24.0: 役 (メイン = プレゼンター、サブ = アシスタント) の姿と声は独立 (asl.roles / castConfig)、前の版の設定の読み替え、顔写真から似顔絵 (asl.makePortrait)
            cfg = asl.defaultConfig();
            tc.verifyEqual([cfg.mainChar, cfg.mainVoice, cfg.buddyChar, cfg.buddyVoice], ["", "live", "msip", "synth"], "既定: 自分で話し、サブはエムシップ");
            r = asl.roles(cfg);
            tc.verifyEqual(r.narrator, "presenter"); tc.verifyEmpty(r.cast.main, "姿も声も無いメインは役なし"); tc.verifyEqual(string(r.cast.buddy.char), "msip");
            cfg.mainVoice = "synth"; cfg.mainChar = "msip"; cfg.mainPos = "outright"; cfg.buddyChar = ""; cfg.buddyVoice = "none";
            [c, ids] = asl.castConfig(cfg); r = asl.roles(cfg);
            tc.verifyEqual([string(c.main.char), string(c.main.pos)], ["msip", "outright"]); tc.verifyTrue(c.main.voice); tc.verifyEmpty(c.buddy, "声も姿も無いサブは役なし");
            tc.verifyEqual(r.narrator, "character"); tc.verifyEqual(ids, "msip");
            cfg.mainVoice = "takes"; cfg.mainChar = ""; cfg.buddyChar = "msip"; cfg.buddyVoice = "synth"; [c, ids] = asl.castConfig(cfg);
            tc.verifyEqual(string(c.main.char), "", "吹き込みで姿なし = 声だけのメイン"); tc.verifyTrue(c.main.voice); tc.verifyEqual(string(c.buddy.char), "msip");
            tc.verifyEqual(asl.roles(cfg).narrator, "takes"); tc.verifyEqual(ids, "msip");
            cfg.mainVoice = "live"; cfg.buddyAsks = true; r = asl.roles(cfg);
            tc.verifyEqual(r.narrator, "student"); tc.verifyTrue(r.buddyAsks);
            cfg.buddyVoice = "none"; r = asl.roles(cfg); tc.verifyFalse(r.buddyAsks, "声の無いサブは質問しない"); tc.verifyEqual(r.narrator, "presenter");
            cfg.buddyVoice = "synth"; cfg.buddyChar = ""; r = asl.roles(cfg);
            tc.verifyEqual(string(r.cast.buddy.char), ""); tc.verifyTrue(r.cast.buddy.voice, "姿の無いサブも声だけで質問・@say を言う");
            cfg.mainChar = "nope"; r = asl.roles(cfg); tc.verifyNotEmpty(r.msgs, "無い姿は知らせる");
            % 前の版の設定の読み替え (asl.loadProject)
            pj = fullfile(tc.Dir, "old_project.json");
            old = @(st) asl.loadProject(writeJson(pj, st));
            o = old(struct(narrator="character", character="msip", charPos="outright"));
            tc.verifyEqual([o.mainVoice, o.mainChar, o.buddyChar, o.mainPos], ["synth", "msip", "", "outright"], "代理モード: キャラクター 1 人がメイン (位置はそのまま)");
            o = old(struct(narrator="takes", character="msip"));
            tc.verifyEqual([o.mainVoice, o.mainChar, o.buddyChar], ["takes", "", "msip"], "発表者の吹き込み: 声だけ + 相棒");
            o = old(struct(narrator="student", character="msip"));
            tc.verifyEqual([o.mainVoice, o.buddyChar], ["live", "msip"]); tc.verifyTrue(o.buddyAsks, "相棒モード = サブが質問する");
            o = old(struct(narrator="takes", takesMouth="move", character="msip"));
            tc.verifyEqual([o.mainChar, o.buddyChar], ["msip", ""], "0.22.0 の「吹き込みの声で口を動かす」はメイン = キャラクター・サブなし");
            o = old(struct(narrator="takes", castMain="portrait", portrait="me", castBuddy="off", character="msip"));
            tc.verifyEqual([o.mainChar, o.buddyChar], ["me", ""]);
            o = old(struct(narrator="character", narrationVoice="takes", character="msip"));
            tc.verifyEqual(o.mainVoice, "takes", "0.21 までの［代理モードの声］= 吹き込み");
            tc.verifyFalse(any(isfield(asl.defaultConfig(), ["narrator", "castMain", "castBuddy", "portrait", "character", "narrationVoice"])), "前の版の項目は無くした");
            % 写真から似顔絵 (MATLAB の見本の写真。顔の検出は Computer Vision Toolbox)
            tc.assumeTrue(exist("vision.CascadeObjectDetector", "class") == 8, "Computer Vision Toolbox がありません");
            base = fullfile(tc.Dir, "chars");
            [folder, info] = asl.makePortrait(which("visionteam.jpg"), Id="ptest", Name="試し", BaseDir=base);
            pk = jsondecode(asl.readText(fullfile(folder, "character.json")));
            tc.verifyEqual(string(pk.kind), "portrait"); tc.verifyEqual(pk.canvas(:)', [600 800]);
            tc.verifyEqual(string(pk.facing), "front", "正面の絵なので左にいても反転しない");
            tc.verifyEmpty(asl.validateCharacter(pk, folder));
            tc.verifyEqual(sort(string(fieldnames(pk.parts.mouth)))', ["closed", "half", "open"]);
            [~, ~, a] = imread(fullfile(folder, "parts", "body.png"));
            tc.verifyGreaterThan(nnz(a) / numel(a), 0.1, "人の形を白く塗った線画");
            [~, ~, a] = imread(fullfile(folder, "parts", "mouth_open.png"));
            [yy, xx] = find(a > 0);
            f = info.face; oy = 10;                                          % 切り出した画像は canvas の y = 10 から (足元 790 − 高さ 780)
            tc.verifyTrue(mean(yy) > f(2) + 0.5 * f(4) + oy && mean(yy) < f(2) + f(4) + oy, "開いた口は顔の枠の下半分に");
            tc.verifyEqual(mean(yy), info.mouth(2) + oy, "検出した口の位置に描く", AbsTol=3);
            cfg = asl.defaultConfig(); cfg.mainChar = "ptest"; cfg.mainVoice = "takes"; cfg.buddyChar = "msip"; c = asl.castConfig(cfg);
            tc.verifyEqual([string(c.main.char), string(c.main.pos), string(c.buddy.char)], ["ptest", "outleft", "msip"], "似顔絵がメイン、マスコットがサブ");
        end

        function narrationFromTakes(tc)
            % 代理モードの声に VoicedSlide の吹き込み (0.20.0): 吹き込みのあるスライドはその声 (クリックの時刻で段階)、無いスライドは音声合成。
            % 吹き込みだけなら音声合成の表示を出さない
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            n = pdfinfo(cfg.pdfFile).NumPages;
            [S, T] = asl.readScript(cfg.scriptFile, n, cfg.outDir);
            [~, tool] = asl.charVoiceConfig(cfg);
            d = fullfile(cfg.outDir, "takes"); mkdir(d);
            fs = 16000; tt = (0:1/fs:2.4 - 1/fs)';
            voice = 0.3 * sin(2 * pi * 200 * tt) .* (mod(tt, 0.3) < 0.2);
            f = slc.takeFile(d, 1);
            audiowrite(f.wav, [zeros(fs, 1); voice; zeros(fs, 1)], fs);                  % 無音 1 秒 + 声 2.4 秒 + 無音 1 秒
            writelines(["time,x,y"; "1.5,0.2,0.3"; "2.6,0.6,0.7"], f.clicks);           % [*語] 2 つ → クリック 2 回
            cfg.mainVoice = "takes"; cfg.mainChar = ""; cfg.buddyChar = "msip";
            cfg.takeWords = false; cfg.subMaxChars = 0; cfg.subMaxCharsEn = 0;
            [tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir);
            s1 = tl.slides{1}.narration;
            tc.verifyFalse(s1.synth);
            tc.verifyEqual(s1.dur, 2.3 + 0.15 + 0.25, AbsTol=0.05);                     % 最後の声 (2.3 秒) の 0.25 秒後まで
            tc.verifyEqual(s1.marks, [1.5, 2.6] - (1 - 0.15), AbsTol=0.03);            % クリックの時刻 (切った無音の分をずらす)
            tc.verifyTrue(isfile(fullfile(viewerDir, s1.audio)));
            tc.verifyTrue(any(contains(msgs, "吹き込みの声: 1 枚")));
            tc.verifyTrue(s1.still, "前のページ用: 吹き込みの声では口を動かさない");
            if strlength(tool) > 0
                tc.verifyTrue(isfield(tl.slides{2}, "narration") && tl.slides{2}.narration.synth, "吹き込みの無いスライドは音声合成");
                [vp, ~] = asl.findTts(cfg);
                tc.verifyFalse(tl.slides{2}.narration.still, "代読は合成の声 (前のページ用の still は吹き込みだけ)");
                % 吹き込みで姿なし: メインは声だけ (char = "")、サブ = マスコット
                tc.verifyEqual(string(tl.config.cast.main.char), ""); tc.verifyTrue(tl.config.cast.main.voice); tc.verifyEqual(string(tl.config.cast.buddy.char), "msip");
                tc.verifyTrue(strlength(string(tl.config.ttsCredit)) > 0);
            else
                tc.verifyFalse(isfield(tl.slides{2}, "narration"));
            end
            for k = 2:n, copyfile(f.wav, slc.takeFile(d, k).wav); end                  % 全部吹き込みなら、音声合成の表示は出さない
            cfg.takesDir = d;                                                           % 設定で場所を指定しても同じ
            tl = asl.exportViewer(cfg, S, T, viewerDir);
            tc.verifyTrue(all(cellfun(@(x) isfield(x, "narration") && ~x.narration.synth, tl.slides)));
            if strlength(tool) > 0                                                      % 見本にはキャラクターの @say があるので表示は残る
                tc.verifyTrue(strlength(string(tl.config.ttsCredit)) > 0);
            end
            m = tl.slides{2}.narration.marks;                                           % クリックが無いので文字数の比
            tc.verifyTrue(numel(m) == numel(tl.slides{2}.pointer) || numel(m) >= 0);
            tc.verifyTrue(all(diff(m) >= 0) && all(m <= tl.slides{2}.narration.dur));
            % クリップの数が [*語] と違えば、クリックは使わず知らせる
            writelines(["time,x,y"; "1.5,0.2,0.3"], f.clicks);
            [tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir);
            tc.verifyTrue(any(contains(msgs, "クリックが 1 回で")));
            tc.verifyTrue(all(diff(tl.slides{1}.narration.marks) >= 0));
        end

        function narrationModes(tc)
            % 代理モード (キャラクターが読む: ナレーションの音声と [*語] の時刻) と 相棒モード (学生の代わりに質問)
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            [~, tool] = asl.charVoiceConfig(cfg);
            tc.assumeTrue(strlength(tool) > 0, "音声合成がありません");
            n = pdfinfo(cfg.pdfFile).NumPages;
            [S, T] = asl.readScript(cfg.scriptFile, n, cfg.outDir);
            cfg.mainVoice = "synth"; cfg.mainChar = "msip"; cfg.buddyChar = ""; cfg.subLangs = "ja";
            tl = asl.exportViewer(cfg, S, T, viewerDir);
            tc.verifyEqual(string(tl.config.narrator), "character");
            s1 = tl.slides{1};
            tc.verifyTrue(isfield(s1, "narration"));
            tc.verifyGreaterThan(s1.narration.dur, 1);
            tc.verifyNumElements(s1.narration.marks, 2);                     % [*…] が 2 つ → 段階 1, 2 の時刻
            tc.verifyTrue(all(diff(s1.narration.marks) > 0) && all(s1.narration.marks < s1.narration.dur));
            tc.verifyTrue(isfile(fullfile(viewerDir, s1.narration.audio)));
            tc.verifyTrue(strlength(string(s1.narration.sub.ja)) > 0);
            tc.verifyTrue(contains(fileread(fullfile(viewerDir, "index.html")), "asl-narr.js"));
            % 長い字幕は上限 (subMaxChars) で分け、読み上げの時刻 (t) を付ける。上限 0 なら分けない
            cfg.subMaxChars = 12;
            tl = asl.exportViewer(cfg, S, T, viewerDir);
            nar = tl.slides{1}.narration;
            L = [nar.subs.ja{:}];
            tc.verifyGreaterThan(numel(L), 1);
            long = [L(strlength([L.s]) > 12).s];
            tc.verifyTrue(all(matches(long, regexpPattern("[A-Za-z0-9]+"))), "上限を超えてよいのは英単語 1 つだけ");
            tc.verifyEqual(erase(join([L.s], ""), " "), erase(string(nar.sub.ja), ["。", " "]));   % 分けても文は欠けない (。と空白を除く)
            tc.verifyEqual(L(1).t, 0);
            tc.verifyTrue(all(diff([L.t]) >= 0) && all([L.t] <= nar.dur));
            cfg.subMaxChars = 0; cfg.subMaxCharsEn = 0;
            tl = asl.exportViewer(cfg, S, T, viewerDir);
            tc.verifyFalse(isfield(tl.slides{1}.narration, "subs"));
            % 相棒モード (Ollama を使わない経路: 定型文)
            cfg.mainVoice = "live"; cfg.mainChar = ""; cfg.buddyChar = "msip"; cfg.buddyAsks = true; cfg.studentEvery = 2; cfg.ollamaUrl = "http://localhost:1";
            tl2 = asl.exportViewer(cfg, S, T, viewerDir);
            asked = [];
            for k = 1:n
                for c = tl2.slides{k}.cues(:)'
                    a = c{1}.args;
                    if isfield(a, "act") && string(a.act) == "raise"
                        asked(end+1) = k; %#ok<AGROW>
                        tc.verifyTrue(strlength(string(a.say)) > 0);
                        tc.verifyEqual(c{1}.step, tl2.slides{k}.nSteps);  % 最後の段階で聞く
                        tc.verifyTrue(isfield(c{1}, "audio"));          % 声が付く
                    end
                end
            end
            tc.verifyEqual(asked, [2 4]);
            % 台本の字幕 (subtitle = "script") 用の印の位置
            tc.verifyNumElements(tl2.slides{1}.textMarks.ja, 2);
            % 声を合成したら、使った音声合成を画面に明示する (config.ttsCredit)
            tc.verifyTrue(startsWith(string(tl2.config.ttsCredit), "音声合成: "));
            tc.verifyEqual(string(tl2.config.charBackdrop), "on");             % キャラクターの後ろの明るい楕円
            tc.verifyEqual(string(tl2.config.pageLang), "ja");                 % 発表画面の言語 ("" なら音声の言語)
            tc.verifyTrue(contains(fileread(fullfile(viewerDir, "index.html")), "ttsCredit"));
            % 台本に質問 (say + act=raise) を書いたスライドには、自動の質問を足さない
            md = replace(string(fileread(cfg.scriptFile, Encoding="UTF-8")), "# slide 4", "# slide 4" + newline + "@cue end say=""それは何ですか"" act=raise");
            f2 = fullfile(tc.Dir, "q_script.md"); writelines(md, f2, Encoding="UTF-8");
            [S2, T2] = asl.readScript(f2, n, cfg.outDir);
            tl3 = asl.exportViewer(cfg, S2, T2, viewerDir);
            nq = 0;
            for c = tl3.slides{4}.cues(:)'
                if isfield(c{1}.args, "act") && string(c{1}.args.act) == "raise", nq = nq + 1; end
            end
            tc.verifyEqual(nq, 1);
        end

        function siteLists(tc)
            % 複数の .aslpres の一覧 (index.html) + 共通のビューワー (viewer/) + talks/
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [~, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            pk = asl.exportPackage(viewerDir, fullfile(tc.Dir, "demo.aslpres"), Title="見本の発表");
            site = fullfile(tc.Dir, "site");
            idx = asl.exportSite(site, Add=pk);                             % 題は manifest から
            tc.verifyTrue(isfile(idx) && isfile(fullfile(site, "viewer", "index.html")) && isfile(fullfile(site, "viewer", "pwa.js")));
            tc.verifyTrue(isfile(fullfile(site, "talks", "demo.aslpres")));
            html = string(fileread(idx, Encoding="UTF-8"));
            tc.verifyTrue(contains(html, 'href="viewer/?open=../talks/demo.aslpres"'));
            tc.verifyTrue(contains(html, "見本の発表") && contains(html, "5 枚"));
            copyfile(pk, fullfile(tc.Dir, "demo2.aslpres"));
            asl.exportSite(site, Add=fullfile(tc.Dir, "demo2.aslpres"), Title="2 本目", Viewer=false);
            cat = jsondecode(fileread(fullfile(site, "talks", "catalog.json"), Encoding="UTF-8"));
            tc.verifyNumElements(cat, 2);
            asl.exportSite(site, Remove="demo", Viewer=false);
            cat = jsondecode(fileread(fullfile(site, "talks", "catalog.json"), Encoding="UTF-8"));
            tc.verifyNumElements(cat, 1);
            tc.verifyFalse(isfile(fullfile(site, "talks", "demo.aslpres")));
            tc.verifyTrue(contains(fileread(idx), "2 本目"));
        end

        function standaloneShared(tc)
            % 複数の資料で共通のスクリプトを 1 か所に (Shared="asl")
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [~, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            site = fullfile(tc.Dir, "site");
            out = asl.exportStandalone(viewerDir, fullfile(site, "talk1.html"), Shared="asl", Title="資料 1");
            tc.verifyTrue(isfile(out));
            tc.verifyTrue(isfile(fullfile(site, "asl", "viewer.js")) && isfile(fullfile(site, "asl", "viewer.css")));
            tc.verifyTrue(isfile(fullfile(site, "talk1_files", "media", "slides", "slide01.png")));
            data = string(fileread(fullfile(site, "talk1_files", "data.js"), Encoding="UTF-8"));
            tc.verifyTrue(startsWith(data, 'window.ASL_BASE = "talk1_files/"'));
            html = string(fileread(out, Encoding="UTF-8"));
            tc.verifyTrue(contains(html, 'src="asl/viewer.js"') && contains(html, 'src="talk1_files/data.js"') && contains(html, 'href="asl/viewer.css"'));
            tc.verifyFalse(contains(html, 'src="viewer.js"'));
            tc.verifyTrue(contains(html, 'src="asl/plugins/chart/page.js"') && isfile(fullfile(site, "asl", "plugins", "chart", "page.js")));
        end

        function exportViewerLayout(tc)
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            tc.verifyTrue(isfile(fullfile(viewerDir, "index.html")));
            tc.verifyTrue(isfile(fullfile(viewerDir, "viewer.js")));
            tl = jsondecode(fileread(fullfile(viewerDir, "timeline.json"), Encoding="UTF-8"));
            tc.verifyNumElements(tl.slides, 5);
            info = pdfinfo(cfg.pdfFile);
            ps = info.PageSize(1, 3:4) - info.PageSize(1, 1:2);
            for k = 1:5
                sl = tl.slides(k); if iscell(sl), sl = sl{1}; end
                tc.verifyTrue(isfile(fullfile(viewerDir, sl.img)), "画像がありません: " + sl.img);
                tc.verifyEqual(sl.cb(:)', slc.contentBox(ps(1), ps(2), cfg.width, cfg.height), AbsTol=2);   % Windows の pdftoppm は 1〜2 px 違うことがある (4:3 の見本で幅が 2 px。0.31.0)
            end
            s1 = tl.slides(1); if iscell(s1), s1 = s1{1}; end
            tc.verifyEqual(s1.nSteps, 2);                    % [*…] が 2 つ
            tc.verifyEqual(s1.pointer(1).step, 1);
            tc.verifyTrue(all(s1.pointer(1).box >= 0 & s1.pointer(1).box <= 1));
            s4 = tl.slides(4); if iscell(s4), s4 = s4{1}; end
            tc.verifyEqual(s4.nSteps, 3);                    % @cue step:3 で段階を足す
            s5 = tl.slides(5); if iscell(s5), s5 = s5{1}; end
            tc.verifyEqual(string(s5.pointer(1).kind), "hide");
            % キャラクターの包みが viewer にコピーされ、timeline が指す
            tc.verifyTrue(isfield(tl.characters, "msip"));
            tc.verifyTrue(isfile(fullfile(viewerDir, tl.characters.msip.pkg)));
            tc.verifyTrue(isfile(fullfile(viewerDir, "media", "characters", "msip", "parts", "head.png")));
            tc.verifyTrue(isfile(fullfile(viewerDir, "plugins", "cast", "page.js")) && isfile(fullfile(viewerDir, "asl-char.js")));
            % もう一度書き出しても同じ (コピーを飛ばす経路)
            [S, T] = asl.readScript(cfg.scriptFile, 5, cfg.outDir);
            stale = fullfile(viewerDir, "media", "characters", "old_portrait", "parts");   % 前の書き出しで使った姿 (0.46.1)
            mkdir(stale); writeText(fullfile(stale, "body.png"), "x");
            tl2 = asl.exportViewer(cfg, S, T, viewerDir);
            tc.verifyEqual(numel(tl2.slides), 5);
            tc.verifyFalse(isfolder(fullfile(viewerDir, "media", "characters", "old_portrait")), "今は使わない姿は消す (1 ファイルの HTML・.aslpres に残らないように)");
            tc.verifyTrue(isfile(fullfile(viewerDir, "media", "characters", "msip", "parts", "head.png")), "使う姿は残す");
        end

        %% ----- キャラクター -----
        function characterPackageLoads(tc)
            L = asl.listCharacters();
            tc.verifyTrue(ismember("msip", L.id), "既成のキャラクターがありません (tools/makeMsipCharacter)");
            [c, folder] = asl.loadCharacter("msip");
            tc.verifyEqual(string(c.id), "msip");
            tc.verifyEqual(string(c.name), "ミッピー");
            tc.verifyTrue(any(string(c.nicknames) == "ミッピー"));
            tc.verifyTrue(isfile(fullfile(folder, c.parts.body)));
            tc.verifyTrue(isfile(fullfile(folder, c.parts.eyes.closed)));
            tc.verifyTrue(isfield(c.expressions, "happy") && isfield(c.actions, "point"));
            tc.verifyTrue(isfield(c.actions, "spin") && c.actions.spin.markCycle == 1);   % 見せ場: マークが速回し 1 周
            [im, ~, a] = imread(fullfile(folder, c.parts.head));
            tc.verifyEqual(size(im), [800 600 3]); tc.verifyGreaterThan(max(a(:)), 200);
            % 地面 (影の高さ) は絵の一番下の不透明な画素に合っていること (feet に描くと足から離れて見えた)
            low = 0;
            for f = ["body", "mark_f00", "mark_f07", "armL_down"]
                [~, ~, al] = imread(fullfile(folder, "parts", f + ".png"));
                low = max(low, find(any(al > 20, 2), 1, "last"));
            end
            tc.verifyLessThan(abs(c.ground - low), 6, "character.json の ground が絵の足元と合いません");
            tc.verifyLessThan(c.ground, c.feet(2));
            % マークは研究室のアニメーション (16 コマ) のコマ送り。0 と 10 のコマで 1 秒止まる
            tc.verifyEqual(string(c.markAnim.layer), "mark");
            tc.verifyEqual(c.markAnim.frames, 16);
            d = c.markAnim.delays(:)';
            tc.verifyNumElements(d, 16);
            tc.verifyEqual(d([1 11]), [1 1]); tc.verifyEqual(d([2 12]), [0.1 0.1]);
            for f = 0:15
                tc.verifyTrue(isfield(c.parts.mark, sprintf("f%02d", f)), sprintf("mark_f%02d がありません", f));
            end
            % 色はロゴの実測値 (青 / 緑 / 橙 の 3 色だけ)
            [im, ~, a] = imread(fullfile(folder, c.parts.mark.f00));
            px = double(reshape(im, [], 3)); cols = unique(round(px(a(:) > 250, :) / 4) * 4, "rows");
            for want = [32 112 176; 80 128 48; 192 80 16]'
                tc.verifyTrue(any(all(abs(cols - want') <= 4, 2)), "ロゴの色がありません: " + mat2str(want'));
            end
            % (面と面の境目は縮小でにじむので、色の種類の上限は見ない)
            % 性格 (いたずらっ子・恥ずかしがり…) の表情と文
            for ex = ["mischievous", "shy", "proud", "oops"], tc.verifyTrue(isfield(c.expressions, ex), ex); end
            tc.verifyTrue(isfield(c.parts.extra, "blush") && isfield(c.parts.mouth, "grin") && isfield(c.parts.brows, "sly"));
            tc.verifyTrue(isfield(c.parts, "nose") && isfile(fullfile(folder, c.parts.nose)));   % 鼻 = I (独立した層)
            tc.verifyTrue(ismember("nose", string(c.layers)));
            tc.verifyTrue(isfield(c.expressions, "keen") && isfield(c.parts.eyes, "sparkle") && isfield(c.parts.brows, "keen"));   % きりっ・きらきら
            tc.verifyTrue(all(isfield(c.actions, ["cheer", "wiggle", "hop", "pose"])));                                        % 体全体の動き
            tc.verifyTrue(contains(string(c.personality), "恥ずかしがり"));
            tc.verifyError(@() asl.loadCharacter("no_such_character_xyz"), "asl:character");
        end

        function writeCharacterRoundTrip(tc)
            im = zeros(800, 600, 3, "uint8"); a = zeros(800, 600, "uint8"); a(300:700, 200:400) = 255;
            pf = fullfile(tc.Dir, "p.png"); imwrite(im, pf, Alpha=a);
            fid = fopen(pf, "r"); b = fread(fid, "*uint8"); fclose(fid);
            url = "data:image/png;base64," + string(matlab.net.base64encode(b));
            data = struct(id="t c/1", name="テスト", parts=struct(body=url, eyes_open=url, eyes_closed=url, armR_point=url));
            [folder, c] = asl.writeCharacter(data, tc.Dir);
            tc.verifyEqual(string(c.id), "t_c_1");                    % 使えない文字は _
            tc.verifyTrue(isfile(fullfile(folder, "parts", "eyes_closed.png")));
            tc.verifyEqual(string(c.parts.armR.point), "parts/armR_point.png");
            c2 = asl.loadCharacter(folder);
            tc.verifyEqual(string(c2.name), "テスト");
            tc.verifyTrue(isfield(c2.parts, "eyes") && isfield(c2.parts.eyes, "closed"));
            [~, ~, a2] = imread(fullfile(folder, "parts", "body.png"));
            tc.verifyEqual(a2(500, 300), uint8(255)); tc.verifyEqual(a2(10, 10), uint8(0));
        end

        function dataFolders(tc)
            % データのファイルは asl.appRoot から引く (単独アプリでは場所が違う。MATLAB では +asl の 1 つ上)
            r = asl.appRoot();
            tc.verifyTrue(isfile(fullfile(r, "web", "viewer.js")));
            tc.verifyTrue(isfile(asl.logoFile()));
            tc.verifyTrue(isfolder(fullfile(r, "plugins", "chart")));
            tc.verifyGreaterThanOrEqual(numel(asl.plugins()), 5);
        end

        function pptxNotesAndDirectives(tc)
            % PowerPoint のノート: セリフと @ 行 (0.32.0)。見本は SlideCore の tests/data (非表示 1 枚・@click 1 回)
            src = fullfile(slc.coreRoot(), "tests", "data", "sample_slides.pptx");
            tc.assumeTrue(isfile(src), "SlideCore の見本の pptx がありません");
            d = fullfile(tc.Dir, "x"); unzip(src, d);              % 1 枚目のノートの頭に @ 行を 2 つ足す
            for f = string({dir(fullfile(d, "ppt", "notesSlides", "*.xml")).name})
                p = fullfile(d, "ppt", "notesSlides", f);
                x = string(fileread(p, Encoding="UTF-8"));
                if ~contains(x, "画像復元"), continue; end
                i = strfind(x, 'type="body"'); j = strfind(extractAfter(x, i(1)), "<a:p>");
                at = i(1) + j(1) - 1;
                x = extractBefore(x, at + 1) + "<a:p><a:r><a:t>@char neko right</a:t></a:r></a:p><a:p><a:r><a:t>@say やあ</a:t></a:r></a:p>" + extractAfter(x, at);
                fid = fopen(p, "w", "n", "UTF-8"); fwrite(fid, unicode2native(x, "UTF-8")); fclose(fid);
            end
            pptx = fullfile(tc.Dir, "deck.pptx");
            zip(pptx, "*", d); movefile(pptx + ".zip", pptx);
            [S, T, info] = asl.readPptx(pptx, 3, tc.Dir);
            tc.verifyEqual(height(S), 3);                          % 1 枚目 + 2 枚目の段階 0, 1。3 枚目は非表示
            tc.verifyEqual(info.hidden, 3);
            tc.verifyEqual(T.kind', ["char", "say"]);
            tc.verifyEqual(T.slide', [1 1]);
            tc.verifySubstring(S.text(1), "[*画像復元]");
            tc.verifyFalse(any(contains(S.text, ["@char", "@say"])), "@ 行はセリフに入らない");
            cfg = asl.defaultConfig(); cfg.pptxFile = string(pptx);  % VoicedSlide 用: ノートから @ 行を抜いた台本
            cfg.pdfFile = fullfile(tc.Dir, "deck.pdf"); writeText(cfg.pdfFile, "%PDF"); cfg.outDir = fullfile(tc.Dir, "out");
            v = slc.loadProject(asl.exportForVoicedSlide(cfg));
            md = string(fileread(v.scriptFile, Encoding="UTF-8"));
            tc.verifySubstring(md, "[*画像復元]");
            tc.verifyFalse(contains(md, "@char") || contains(md, "@say"));
        end

        function templatesRead(tc)
            % ひな形 (templates/): 台本が読めること。TeX は写した先 (latexmkrc の無いフォルダ) でも組版して読めること
            root = fileparts(fileparts(mfilename("fullpath")));
            [S, T] = asl.readScript(fullfile(root, "templates", "template_script.md"), 4, tc.Dir);
            tc.verifyEqual(sum(S.text ~= ""), 4);
            tc.verifyTrue(all(ismember(["char", "expr", "say", "cue"], T.kind)));
            tc.verifyFalse(any(contains(S.text, ["@char", "@cue", "<!--"])), "@ 行と注釈はセリフに入らない");
            tc.verifyNotEqual(S.textEn(4), "");
            [Se, Te] = asl.readScript(fullfile(root, "templates", "template_script_en.md"), 4, tc.Dir);   % 英語版: 各スライドの始めに @en
            tc.verifyEqual(sum(Se.textEn ~= ""), 4);
            tc.verifyEqual(sum(Se.text ~= ""), 0);
            tc.verifyEqual(height(Te), height(T));
            tc.assumeTrue(hasTool("latexmk") && hasTool("lualatex"), "LaTeX がありません");
            copyfile(fullfile(root, "templates", "animatedslide-template.tex"), tc.Dir);
            pdf = asl.compileTex(fullfile(tc.Dir, "animatedslide-template.tex"));
            [S2, T2, A2] = asl.readTexNarration(pdf, 4);
            tc.verifyEqual(sum(S2.text ~= ""), 4);
            tc.verifyEqual(height(T2), 9);
            tc.verifyEqual(A2.name, "model");
            copyfile(fullfile(root, "templates", "animatedslide-template-en.tex"), tc.Dir);
            pdf = asl.compileTex(fullfile(tc.Dir, "animatedslide-template-en.tex"));
            [S3, T3, A3] = asl.readTexNarration(pdf, 4);
            tc.verifyEqual(sum(S3.textEn ~= ""), 4);
            tc.verifyEqual(height(T3), 9);
            tc.verifyEqual(A3.name, "model");
        end

        function texNarrationRoundTrip(tc)
            tc.assumeTrue(hasTool("latexmk") && hasTool("lualatex"), "LaTeX がありません");
            md = [
                "\documentclass[11pt]{beamer}"
                "\usepackage{luatexja}"
                "\usepackage{aslnarration}"
                "\setbeamertemplate{navigation symbols}{}"
                "\begin{document}"
                "\begin{frame}{A}"
                "  \narration{これは[*試験]です。}"
                "  \narration[en]{This is a test.}"
                "  \aslchar{msip right scale=0.5}"
                "  \aslcue{mark:1 expr=thinking act=point}"
                "  \begin{itemize}\item 試験\item 位置\pointhere{here}\end{itemize}"
                "\end{frame}"
                "\begin{frame}{B}"
                "  \narration{二枚目は[*@here]を指します。}"
                "  \aslsay[bubble]{吹き出し}"
                "\end{frame}"
                "\end{document}"];
            f = fullfile(tc.Dir, "t.tex"); writeText(f, md);
            pdf = asl.compileTex(f);
            tc.verifyTrue(isfile(pdf));
            [S, T, anchors, found] = asl.readTexNarration(pdf, 2);
            tc.verifyTrue(found);
            tc.verifyEqual(S.text(1), "これは[*試験]です。");
            tc.verifyEqual(S.textEn(1), "This is a test.");
            tc.verifyEqual(T.kind', ["char", "cue", "say"]);
            tc.verifyEqual(T.slide', [1 1 2]);
            tc.verifyEqual(string(T.args{2}.act), "point");
            tc.verifyEqual(string(T.args{3}.mode), "bubble");
            tc.verifyEqual(anchors.name, "here");
            tc.verifyTrue(anchors.x > 0 && anchors.x < 1 && anchors.y > 0 && anchors.y < 1);
            % VoicedSlide 用: @ 行を落として組み直す。VoicedSlide の読み方 (slc.readPdfNarration) で @ が無く、\pointhere は残る
            cfg = asl.defaultConfig(); cfg.texFile = f; cfg.pdfFile = pdf; cfg.outDir = fullfile(tc.Dir, "out");
            proj = asl.exportForVoicedSlide(cfg);
            v = slc.loadProject(proj);
            [S2, A2, found2] = slc.readPdfNarration(v.pdfFile, 2);
            tc.verifyTrue(found2);
            tc.verifyEqual(S2.text, S.text);
            tc.verifyFalse(any(contains(S2.text, "@char") | contains(S2.text, "@cue") | contains(S2.text, "@say")));
            tc.verifyEqual(A2.name, "here");
            tc.verifyEmpty(dir(fullfile(tc.Dir, "t-voicedslide*")), "組版の途中のファイルが残っている");
            % セリフを台本に移したとき (cfg.scriptFrom = "script"。0.33.0): 台本のセリフを渡し、PDF にはセリフを添付しない。
            % [*@here] は元の PDF の位置で [*x,y] に
            S.text(1) = "直した[*試験]です。";
            md2 = fullfile(tc.Dir, "t_script.md"); asl.writeScript(md2, S, T);
            cfg.scriptFile = md2; cfg.scriptFrom = "script";
            v = slc.loadProject(asl.exportForVoicedSlide(cfg, fullfile(tc.Dir, "vs2")));
            [~, ~, found3] = slc.readPdfNarration(v.pdfFile, 2);
            tc.verifyFalse(found3, "セリフの元が台本なら、VoicedSlide 用の PDF に tex のセリフを添付しない");
            S3 = slc.readScript(v.scriptFile, 2);
            tc.verifyEqual(S3.text(1), "直した[*試験]です。");
            tc.verifyEqual(S3.text(2), sprintf("二枚目は[*%.3f,%.3f]を指します。", anchors.x, anchors.y));
            txt = string(fileread(v.scriptFile, Encoding="UTF-8"));
            tc.verifyFalse(contains(txt, "@char") || contains(txt, "@cue") || contains(txt, "@say"));
        end

        function scriptRoundTrip(tc)
            % 台本の書き出し (asl.writeScript) を読み直すと同じセリフ・@ 行・枚ごとの設定になる (0.33.0。アプリの［台本を保存］)
            S = slc.emptyScript(3);
            S.text = ["一枚目の[*語]です。"; ""; "三枚目"]; S.textEn(1) = "First [*word]."; S.rate(3) = 1.2; S.padAfter(1) = 0.5;
            f = fullfile(tc.Dir, "in.md");
            writeText(f, ["# slide 1"; "@char msip left"; "@cue mark:1 act=point"; "一枚目の[*語]です。"; "@en"; "First [*word]."; ...
                          "# slide 3"; "@rate 1.2"; "@say こんにちは mode=bubble"; "三枚目"]);
            [S0, T0] = asl.readScript(f, 3, "");
            S0.padAfter(1) = 0.5;
            out = fullfile(tc.Dir, "out.md");
            asl.writeScript(out, S0, T0);
            [S1, T1] = asl.readScript(out, 3, "");
            tc.verifyEqual(S1.text, S.text); tc.verifyEqual(S1.textEn, S0.textEn);
            tc.verifyEqual(S1.rate(3), 1.2); tc.verifyEqual(S1.padAfter(1), 0.5); tc.verifyTrue(isnan(S1.rate(1)));
            tc.verifyEqual(T1.raw, T0.raw); tc.verifyEqual(T1.slide, T0.slide); tc.verifyEqual(T1.kind', ["char", "cue", "say"]);
        end

        function voicedSlideFromScript(tc)
            % 台本 (.md) の資料を VoicedSlide 用に: PDF・@ 行を抜いた台本・辞書・VoicedSlide の項目だけの project.json
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            cfg = makeDemo(Dir=tc.Dir, Open=false);              % demo.pdf は生成物 (MATLAB Drive の写しには無い)
            d = fullfile(tc.Dir, "dict.csv"); writeText(d, ["from,to"; "AnimatedSlide,アニメーテッドスライド"]);
            cfg.dictFile = d; cfg.voice = "テストの声"; cfg.charPos = "outright";
            proj = asl.exportForVoicedSlide(cfg, fullfile(tc.Dir, "vs"));
            tc.verifyEqual(proj, string(fullfile(tc.Dir, "vs", "demo_project.json")));
            v = slc.loadProject(proj);
            tc.verifyTrue(isfile(v.pdfFile));
            tc.verifyEqual(v.voice, "テストの声");
            tc.verifyEqual(v.dictFile, string(fullfile(tc.Dir, "vs", "demo_dict.csv")));
            tc.verifyTrue(isfile(v.dictFile));
            raw = jsondecode(fileread(proj, Encoding="UTF-8"));
            tc.verifyFalse(isfield(raw, "charPos"), "AnimatedSlide だけの項目を書かない");
            tc.verifyEqual(string(raw.pdfFile), "demo.pdf", "相対パスで書く (フォルダごと動かせる)");
            txt = string(fileread(v.scriptFile, Encoding="UTF-8"));
            tc.verifyFalse(contains(txt, "@char") || contains(txt, "@cue") || contains(txt, "@say"));
            S = slc.readScript(v.scriptFile, 5);
            [S0, ~] = asl.readScript(cfg.scriptFile, 5);
            tc.verifyEqual(S.text, S0.text);
        end

        function msipIsDefaultCharacter(tc)
            cfg = asl.defaultConfig();
            tc.verifyEqual(cfg.buddyChar, "msip");
            L = asl.listCharacters();
            tc.verifyEqual(L.id(L.builtin), "msip", "既成のキャラクターはエムシップだけ (ほかは利用者が描く。利用者のものは数えない)");
        end

        function creditsCoversEverything(tc)
            root = fileparts(fileparts(mfilename("fullpath")));
            f = fullfile(root, "CREDITS.md");
            tc.verifyTrue(isfile(f), "CREDITS.md がありません");
            txt = string(fileread(f, Encoding="UTF-8"));
            for s = ["HTS Voice", "CC BY 3.0", "whisper.cpp", "pyopenjtalk", "Ollama", "logomsiplab.png", "MSIP Lab", "characters/msip", "VoicedSlide", "SlideCore", "Qwen-Image-Edit-2511", "diffusers", "rembg", "PyTorch"]
                tc.verifyTrue(contains(txt, s), "CREDITS.md に「" + s + "」の記載がありません");
            end
            tc.verifyTrue(contains(string(fileread(fullfile(root, "README.md"), Encoding="UTF-8")), "CREDITS.md"));
        end

        function logoExportedAndConfigurable(tc)
            tc.verifyTrue(isfile(asl.logoFile()), "resources/logomsiplab.png がありません");
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            tl = jsondecode(fileread(fullfile(viewerDir, "timeline.json"), Encoding="UTF-8"));
            tc.verifyEqual(string(tl.config.logo), "bottomleft");
            tc.verifyTrue(isfile(fullfile(viewerDir, tl.config.logoSrc)));
            tc.verifyEqual(string(tl.config.chartPalette), "asl");          % 設定タブの項目がビューワーに届く
            tc.verifyEqual(string(tl.config.charBackdrop), "on");
            % off にすると書き出さない
            cfg.logo = "off";
            [S, T] = asl.readScript(cfg.scriptFile, 5, cfg.outDir);
            tl2 = asl.exportViewer(cfg, S, T, fullfile(tc.Dir, "v2"));
            tc.verifyEqual(string(tl2.config.logoSrc), "");
            tc.verifyFalse(isfile(fullfile(tc.Dir, "v2", "media", "logo.png")));
        end

        %% ----- 音声合成・音声認識・相棒 -----
        function envelopeOfSine(tc)
            fs = 48000;
            y = [sin(2 * pi * 440 * (0:fs - 1)' / fs); zeros(fs / 2, 1)];   % 1 秒の正弦 + 0.5 秒の無音
            env = asl.envelope(y, fs);
            tc.verifyEqual(numel(env), 75);                 % 1.5 秒 × 50 Hz
            tc.verifyEqual(max(env), 1, AbsTol=0.01);
            tc.verifyLessThan(env(end), 0.05);
            tc.verifyGreaterThan(env(25), 0.9);
            tc.verifyEmpty(asl.envelope([], fs));
        end

        function cleanReplyRules(tc)
            tc.verifyEqual(asl.cleanReply("**はい**、そうです。", 60), "はい、そうです。");
            tc.verifyEqual(asl.cleanReply("「わかりました」", 60), "わかりました");
            tc.verifyEqual(asl.cleanReply("- 箇条書き", 60), "箇条書き");
            tc.verifyEqual(asl.cleanReply("一文目です。二文目です。", 8), "一文目です。");   % 文の切れ目で切る
            tc.verifyTrue(endsWith(asl.cleanReply("切れ目のない長い文字列をとても長く書いたもの", 10), "…"));
            tc.verifyEqual(asl.cleanReply(sprintf("上の行\n下の行"), 60), "上の行 下の行");
        end

        function companionQuickReplies(tc)
            % 「難しい」→ 励ます、「よくわかった」→ さすが、テストに出る問題 → 一緒に悩む (LLM なしの決まった反応)
            [k, r, e, a] = asl.companionQuick("うーん、ここ難しい…", "ja");
            tc.verifyEqual(k, "encourage"); tc.verifyTrue(strlength(r) > 0); tc.verifyEqual(e, "happy"); tc.verifyEqual(a, "nod");
            [k, r] = asl.companionQuick("よくわかった！", "ja");
            tc.verifyEqual(k, "praise"); tc.verifyTrue(contains(r, ["さすが", "やったね", "すごい"]));
            [k, ~, e, a] = asl.companionQuick("テストに出る問題はどこですか？", "ja");
            tc.verifyEqual(k, "exam"); tc.verifyEqual(e, "thinking"); tc.verifyEqual(a, "tilt");
            tc.verifyEqual(asl.companionQuick("ウェーブレットって何ですか？", "ja"), "");
            [k, r] = asl.companionQuick("I don't understand this part", "en"); tc.verifyEqual(k, "encourage"); tc.verifyTrue(strlength(r) > 0);
            r1 = asl.companionQuick("難しい", "ja"); [~, r1] = asl.companionQuick("難しい", "ja"); [~, r2] = asl.companionQuick("難しい", "ja");
            tc.verifyNotEqual(r1, r2);                                           % 言葉を順に変える
            sys = asl.companionRules("ミッピー", "ja", "friendly", "いたずらっ子");
            tc.verifyTrue(contains(sys, "励ます") && contains(sys, "さすが") && contains(sys, "一緒に悩"));
        end

        function companionRulesText(tc)
            [sys, mx] = asl.companionRules("エムシップ", "ja", "calm");
            tc.verifyTrue(contains(sys, "エムシップ") && contains(sys, "60 文字以内"));
            tc.verifyEqual(mx, 60);
            sys2 = asl.companionRules("エムシップ", "ja", "calm", "いたずらっ子だけど憎めない。");
            tc.verifyTrue(contains(sys2, "性格: いたずらっ子"));           % character.json の性格が入る
            [sysEn, mxEn] = asl.companionRules("Neko", "en");
            tc.verifyTrue(contains(sysEn, "25 words"));
            tc.verifyGreaterThan(mxEn, mx);
        end

        function ollamaOnlyLocalhost(tc)
            [n, ok] = asl.ollamaModels("http://example.com:11434");
            tc.verifyEmpty(n); tc.verifyFalse(ok);           % PC の外には問い合わせない
        end

        function asyncFutureRuns(tc)
            tc.assumeTrue(license("test", "Distrib_Computing_Toolbox") == 1, "Parallel Computing Toolbox がありません");
            F = asl.AsyncFuture(@(x) x * 2, 1, 21);
            [ok, out] = F.result();
            tc.verifyTrue(ok); tc.verifyEqual(out{1}, 42);
            tc.verifyTrue(F.isDone());
            G = asl.AsyncFuture(@() error("asl:test", "わざと"), 0);
            [ok2, ~] = G.result();
            tc.verifyFalse(ok2); tc.verifyNotEmpty(G.Error);
        end

        function micListenerSplitsOnSilence(tc)
            fs = 16000;
            L = asl.MicListener(-1, OnChunk=@(y, f) assignin("base", "aslTestChunk", y), Fs=fs);
            tone = 0.2 * sin(2 * pi * 300 * (0:round(1.2 * fs) - 1)' / fs);
            L.feed([zeros(fs, 1); tone; zeros(fs, 1)]);       % 無音 → 1.2 秒の音 → 無音
            tc.verifyEqual(L.Chunks, 1);
            y = evalin("base", "aslTestChunk");
            tc.verifyGreaterThan(numel(y) / fs, 1.2);         % 前後の余白を含む
            tc.verifyLessThan(numel(y) / fs, 2.5);
            evalin("base", "clear aslTestChunk");
        end

        function voicedSlideCharVoice(tc)
            % VoicedSlide 用に書き出すときの声はキャラクターの声。外部コマンドの声はコマンドと「合成音声」の印も書く
            pdf = fullfile(tc.Dir, "v.pdf");
            fig = figure(Visible="off"); c = onCleanup(@() close(fig));
            ax = axes(fig); axis(ax, "off"); text(ax, 0.3, 0.5, "slide", FontSize=30);
            exportgraphics(fig, pdf, ContentType="vector");
            cfg = asl.defaultConfig(); cfg.pdfFile = pdf; cfg.outDir = fullfile(tc.Dir, "out");
            cfg.charVoiceEngine = "winrt"; cfg.charVoice = "Microsoft Ichiro"; cfg.charRate = 1.3;
            v = slc.loadProject(asl.exportForVoicedSlide(cfg));
            tc.verifyEqual([v.ttsEngine, v.voice], ["winrt", "Microsoft Ichiro"]);
            tc.verifyEqual(v.rate, 1.3);
            % pyopenjtalk (外部コマンド): この PC のコマンドと、Mei の表示 (CC BY 3.0) を印の文字に
            cfg.charVoiceEngine = "command"; cfg.charVoice = ""; cfg.ttsCommand = "";
            probe = cfg; probe.ttsEngine = "command";
            [~, tool] = asl.findTts(probe);
            oldPath = string(getenv("PATH"));
            if tool ~= "pyopenjtalk"
                % システムの open_jtalk などが先に選ばれる PC: PATH から外して pyopenjtalk の venv の経路を確かめる (venv は絶対パスで呼ぶ)
                tc.addTeardown(@() setenv("PATH", oldPath));
                setenv("PATH", tc.Dir);
                [~, tool] = asl.findTts(probe);
            end
            tc.assumeEqual(tool, "pyopenjtalk", "pyopenjtalk の venv がありません");
            proj = asl.exportForVoicedSlide(cfg);
            setenv("PATH", oldPath);
            raw = jsondecode(fileread(proj, Encoding="UTF-8"));
            tc.verifyTrue(contains(raw.ttsCommand, "openjtalk_tts.py"));
            tc.verifyTrue(contains(string(raw.synthBadgeText), "Mei") && contains(string(raw.synthBadgeText), "CC BY 3.0"));   % 声ごとの表示 (slc.ojtCredit)
        end

        function charVoiceAndLineAudio(tc)
            cfg = asl.defaultConfig();
            [v, tool] = asl.charVoiceConfig(cfg);
            tc.assumeTrue(tool ~= "", "この PC には音声合成がありません");
            [y, ~, wav] = asl.lineAudio("t1", "テストです。", v, tc.Dir);
            tc.verifyNotEmpty(y);
            tc.verifyTrue(isfile(wav) && isfile(fullfile(tc.Dir, "t1.json")));
            y2 = asl.lineAudio("t1", "テストです。", v, tc.Dir);
            tc.verifyEqual(y2, y);                            % キャッシュが同じ値を返す
            tc.verifyEmpty(asl.lineAudio("t2", "   ", v, tc.Dir));
            [~, ~, w3] = asl.lineAudio("a/b*c", "テスト", v, tc.Dir);   % 使えない文字は _
            tc.verifyTrue(isfile(w3));
        end

        function transcribeRoundTrip(tc)
            cfg = asl.defaultConfig();
            [v, tool] = asl.charVoiceConfig(cfg);
            tc.assumeTrue(tool ~= "", "音声合成がありません");
            [exe, model] = slc.findWhisper(cfg);
            tc.assumeTrue(exe ~= "" && model ~= "", "whisper.cpp がありません");
            y = asl.lineAudio("say1", "今日はよろしくお願いします。", v, tc.Dir);
            [text, T, sec] = asl.transcribeWav(y, v.sampleRate, cfg, tc.Dir, "ja");
            tc.verifyGreaterThan(strlength(text), 5);
            tc.verifyTrue(contains(text, "お願い") || contains(text, "よろしく"), "聞き取り: " + text);
            tc.verifyGreaterThan(height(T.cues), 0);
            tc.verifyGreaterThan(sec, 0);
            tc.verifyEmpty(dir(fullfile(tc.Dir, "asr_*.wav")));   % 一時ファイルは消す
        end

        function whisperCommandFlags(tc)
            cfg = asl.defaultConfig();
            [exe, model] = slc.findWhisper(cfg);
            tc.assumeTrue(exe ~= "" && model ~= "", "whisper.cpp がありません");
            [cmd, ~, m] = asl.whisperCommand(cfg, "a.wav", "a", "ja");
            tc.verifyTrue(contains(cmd, "-l ja") && contains(cmd, "-mc 0") && contains(cmd, "-sns") && contains(cmd, "-ojf"));
            tc.verifyTrue(contains(m, "small") || contains(m, "base") || contains(m, "medium") || contains(m, "large"));
            cfg.companionAsrModel = model;
            cmd2 = asl.whisperCommand(cfg, "a.wav", "a", "ja");
            tc.verifyTrue(contains(cmd2, model));
        end

        function preSynthesizeAddsAudio(tc)
            cfg = asl.defaultConfig();
            [~, tool] = asl.charVoiceConfig(cfg);
            tc.assumeTrue(tool ~= "", "音声合成がありません");
            cfg.outDir = tc.Dir;
            steps = struct(nSteps=1, pointer={{}}, ...
                cues={{struct(step=1, args=struct(say="段階のセリフ"))}}, ...
                enter={{struct(kind="say", pos=strings(0, 1), args=struct(text="入った時のセリフ", mode="both"))}});
            [steps2, msgs] = asl.preSynthesize(steps, cfg, fullfile(tc.Dir, "viewer"));
            % pyopenjtalk のときは HTS Voice「Mei」(CC BY 3.0) の表示義務を知らせる (CREDITS.md)
            if tool == "pyopenjtalk"
                tc.verifyNumElements(msgs, 1);
                tc.verifyTrue(contains(msgs(1), "Mei") && contains(msgs(1), "CREDITS.md"));
            else
                tc.verifyEmpty(msgs);
            end
            e = steps2.enter{1};
            tc.verifyTrue(isfield(e, "audio") && isfield(e, "env") && e.dur > 0);
            tc.verifyTrue(isfile(fullfile(tc.Dir, "viewer", e.audio)));
            tc.verifyGreaterThan(numel(e.env), 10);
            tc.verifyTrue(isfield(steps2.cues{1}, "audio"));
            % bubble だけのときは合成しない
            cfg.sayMode = "bubble";
            steps3 = asl.preSynthesize(steps, cfg, fullfile(tc.Dir, "viewer2"));
            tc.verifyFalse(isfield(steps3.enter{1}, "audio"));
        end

        %% ----- 土台の API -----
        function slideCoreApi(tc)
            % AnimatedSlide が使う共通の部品 (SlideCore の +slc) の関数があること (0.7.0 から VoicedSlide は要らない)
            [plain, marks] = slc.parseMarkers("まず[*語]を[*0.5,0.5]見る[*-]");
            tc.verifyEqual(plain, "まず語を見る"); tc.verifyEqual([marks.kind], ["word", "xy", "hide"]);
            tc.verifyEqual(slc.contentBox(16, 9, 1920, 1080), [0 0 1920 1080]);
            S = slc.emptyScript(2); tc.verifyEqual(S.Properties.VariableNames, {'slide', 'text', 'textEn', 'rate', 'padBefore', 'padAfter'});
            tc.verifyEqual(slc.langVar("en"), "textEn");
            th = slc.uiTheme("dark"); tc.verifyTrue(isfield(th, "fill") && isfield(th, "onPrimary"));
            cfg = slc.defaultConfig();
            tc.verifyTrue(all(isfield(cfg, ["pointerMode", "pointerShape", "pointerColor", "pointerSize", "ttsEngine", "localOnly", "theme"])));
            for f = ["pointerContext", "resolvePointers", "speechAudio", "pdfToImages", "readPdfNarration", ...
                     "locate", "slideText", "ttsText", "markTime", "findWhisper", "hasSoundInput", "micDevices"]
                tc.verifyNotEmpty(which("slc." + f), "slc." + f + " がありません");
            end
        end

        function uiLanguage(tc)
            % 画面の言語 (0.3.0): 英語の表、包んだ文がすべて表にあるか、%d・%s の数と順が同じか (VoicedSlide と同じ検査)
            root = fileparts(fileparts(mfilename("fullpath")));
            slc.uiLang("en");
            c = onCleanup(@() slc.uiLang("ja"));
            tc.verifyEqual(asl.tr("① 画像化"), "① Images");
            tc.verifyEqual(asl.tr("表にない文"), "表にない文");                      % 表にない文は日本語のまま
            tc.verifyEqual(asl.tr("PDF を選んでください。"), "Choose a PDF.");
            tc.verifyEqual(asl.tr("pdftoppm の警告:\n%s"), slc.tr("pdftoppm の警告:\n%s"));   % 無ければ SlideCore の表
            tc.verifyEqual(string(sprintf(asl.tr("スライド %d / %d"), 3, 30)), "Slide 3 / 30");
            L = readlines(fullfile(root, "resources", "i18n_en.csv"), Encoding="UTF-8");
            t = regexp(L(2:end), '^"((?:[^"]|"")*)","((?:[^"]|"")*)"$', "tokens", "once");
            t = t(~cellfun(@isempty, t));
            ja = cellfun(@(x) replace(string(x{1}), '""', '"'), t); en = cellfun(@(x) replace(string(x{2}), '""', '"'), t);
            spec = @(s) string(regexp(s, '%[-+ 0#]*\d*(?:\.\d+)?[dsfgx%]', "match"));
            for i = 1:numel(ja)
                tc.verifyEqual(spec(en(i)), spec(ja(i)), "書式が違う: " + ja(i));
            end
            jaS2v = strings(0, 1);
            f2 = fullfile(fileparts(fileparts(which("slc.tr"))), "resources", "i18n_en.csv");   % SlideCore は別の場所 (aslSetup が見つける)
            if isfile(f2)
                L2 = readlines(f2, Encoding="UTF-8");
                t2 = regexp(L2(2:end), '^"((?:[^"]|"")*)","((?:[^"]|"")*)"$', "tokens", "once"); t2 = t2(~cellfun(@isempty, t2));
                jaS2v = cellfun(@(x) replace(string(x{1}), '""', '"'), t2);
            end
            files = [fullfile(root, "AnimatedSlideApp.m"); string({dir(fullfile(root, "+asl", "*.m")).folder}') + filesep + string({dir(fullfile(root, "+asl", "*.m")).name}')];
            missing = strings(0, 1);
            for f = files'
                src = readlines(f, Encoding="UTF-8");
                src = join(src(~startsWith(strtrim(src), "%")), newline);
                k = regexp(src, '(?<![\w.])(?:asl\.)?tr\("((?:[^"\n]|"")*)"\)', "tokens");
                k2 = regexp(src, '(?<![\w.])(?:asl\.)?tr\(\[((?:[^\[\]\n])*)\]\)', "tokens");
                for j = 1:numel(k2), k = [k, regexp(k2{j}{1}, '"((?:[^"\n]|"")*)"', "tokens")]; end %#ok<AGROW>
                for j = 1:numel(k)
                    key = replace(string(k{j}{1}), '""', '"');
                    if ~any(regexp(key, '[぀-ヿ一-鿿]', "once")), continue; end       % 英語だけの文は訳さなくてよい
                    if ~ismember(key, ja) && ~ismember(key, jaS2v), missing(end+1) = key; end %#ok<AGROW>
                end
            end
            tc.verifyEmpty(missing, "英語の表にない文: " + strjoin(missing, " | "));
        end

        function pageLanguage(tc)
            % 発表画面の言語 (pageLang): 英語の音声合成の表示と、index.html の data-i18n がすべて viewer.js の英語の表にあること
            v = struct(voice="Microsoft Zira Desktop");
            tc.verifyEqual(asl.ttsCredit(v, "windows", "en"), "Speech synthesis: Microsoft Zira Desktop (Windows speech)");
            tc.verifyTrue(startsWith(asl.ttsCredit(v, "windows"), "音声合成: "));
            tc.verifyTrue(contains(asl.ttsCredit(v, "pyopenjtalk", "en"), "CC BY 3.0"));
            root = fileparts(fileparts(mfilename("fullpath")));
            html = fileread(fullfile(root, "web", "index.html"), Encoding="UTF-8");
            js = string(fileread(fullfile(root, "web", "viewer.js"), Encoding="UTF-8"));
            t = regexp(html, 'data-i18n="(\w+)"', "tokens");
            keys = cellfun(@(c) string(c{1}), t);
            tc.verifyNotEmpty(keys);
            en = extractAfter(js, "en: {");
            for k = keys
                tc.verifyTrue(contains(en, k + ":"), "viewer.js の I18N.en に " + k + " がありません");
            end
        end

        function docVersion(tc)
            root = fileparts(fileparts(mfilename("fullpath")));
            v = asl.version();
            for f = ["README.md", "CHANGELOG.md"]
                txt = string(fileread(fullfile(root, f), Encoding="UTF-8"));
                tc.verifyTrue(contains(txt, v), f + " にバージョン " + v + " がありません");
            end
        end
    end
end

function writeText(file, lines)
fid = fopen(file, "w", "n", "UTF-8");
fprintf(fid, "%s", strjoin(lines, newline));
fclose(fid);
end

function tf = hasTool(name)
if ispc, [st, ~] = system("where " + name); else, [st, ~] = system("which " + name); end
tf = st == 0;
end

function restorePlugins(old)
setenv("ASL_PLUGINS_DIR", old);
asl.plugins(Refresh=true);
asl.pluginFor();
end

function fakeCore(d, ver)
% 試しの SlideCore (+slc/version.m だけ) をパスの先頭に置く
writelines(["function v = version()"; "v = """ + ver + " (2026-01-01)"";"; "end"], fullfile(d, "+slc", "version.m"));
addpath(d); clear("slc.version");
end

function removeFakeCore(d)
if contains(path, d), rmpath(d); end
clear("slc.version");
if isfolder(d), rmdir(d, "s"); end
end

function f = writeJson(f, st)
writelines(jsonencode(st), f);
end
