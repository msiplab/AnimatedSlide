classdef tPlugins < matlab.unittest.TestCase
    % TPLUGINS  プラグインの仕組みと組み込みのプラグインのテスト (0.15.0 で tAsl.m から分けた)
    %
    %   runtests("tests")        % tAsl と一緒に
    %   組み込み (plugins/<id>/) の登録・設定・ページのファイル、背景・前景 (scene)、クイズ・分岐 (quiz)、
    %   宣言だけのプラグイン (asl.PresetPlugin)、MATLAB のコードのプラグイン (asl.LivePlugin と許可)。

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
        function pluginRegistry(tc)
            % プラグイン (0.9.0): 組み込みの一覧・@ 行の語 → プラグイン (factory)・ページが読むファイルの並び (1 か所)
            P = asl.plugins(Refresh=true);
            tc.verifyTrue(ismember("chart", [P.id]));
            obj = asl.pluginFor("chart");
            tc.verifyClass(obj, "aslChartPlugin");
            tc.verifyTrue(isa(obj, "asl.Plugin"));
            tc.verifyEqual(obj.Id, "chart");
            tc.verifySameHandle(asl.pluginFor("chart"), obj);             % 使い回す
            tc.verifyEmpty(asl.pluginFor("nosuchdirective"));
            [js, css] = asl.webScripts();
            rel = [js.rel];
            tc.verifyEqual(rel(1), "viewer.js"); tc.verifyEqual(rel(end), "asl-input.js");
            tc.verifyTrue(ismember("plugins/chart/page.js", rel));
            tc.verifyTrue(all(isfile([js.src, css.src])));
            html = asl.pageHtml("<html><head><link rel=""stylesheet"" href=""viewer.css""></head><body><script src=""old.js""></script></body></html>");
            tc.verifyFalse(contains(html, "old.js"));
            tc.verifyEqual(count(html, "<script src="), numel(js));
            tc.verifyEqual(count(html, "viewer.css"), 1);
            % プラグインの設定: 既定値が asl.defaultConfig に入り、見出し・ラベル・選択肢の英訳がある (plugins/<id>/i18n_en.csv)
            [items, pd] = asl.pluginSettings();
            cfg = asl.defaultConfig();
            for f = string(fieldnames(pd))', tc.verifyEqual(cfg.(f), pd.(f), f); end
            tc.verifyEqual(cfg.chartPalette, "asl");
            slc.uiLang("en"); c = onCleanup(@() slc.uiLang("ja"));
            [itemsEn] = asl.pluginSettings();
            for i = 1:size(items, 1)
                tc.verifyFalse(any(regexp(itemsEn{i, 2}, '[぀-ヿ一-鿿]', "once")), "英訳が無い: " + itemsEn{i, 2});
                if string(itemsEn{i, 3}) == "dropdown2"
                    tc.verifyFalse(any(contains(itemsEn{i, 4}{1}, regexpPattern('[぀-ヿ一-鿿]'))), "選択肢の英訳が無い: " + strjoin(itemsEn{i, 4}{1}, ", "));
                end
            end
            clear c
            % 組み込みのプラグインは JS のどれかで ASL.plugins.register で登録する (ASL.onSlide を包まない。course/cert.js は部品だけ)
            for p = P'
                if isempty(p.js), continue; end
                reg = false;
                for f = p.js
                    src = string(fileread(fullfile(p.dir, f), Encoding="UTF-8"));
                    reg = reg || contains(src, "ASL.plugins.register(""" + p.id + """");
                    tc.verifyFalse(contains(src, "ASL.onSlide = "), p.id + "/" + f + " が ASL.onSlide を包んでいる");
                end
                tc.verifyTrue(reg, p.id + " が ASL.plugins.register で登録していない");
            end
        end

        function sceneBackground(tc)
            % 背景・前景 (plugins/scene、0.11.0): 画像 + カメラワーク + 余白、動画 (WebM に変換)、前景の文字、設定の既定の画像
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            imwrite(uint8(repmat(reshape([40 80 160], 1, 1, 3), 90, 160)), fullfile(tc.Dir, "bg.png"));
            imwrite(uint8(repmat(reshape([200 120 40], 1, 1, 3), 40, 40)), fullfile(tc.Dir, "def.png"));
            md = string(fileread(cfg.scriptFile, Encoding="UTF-8"));
            md = replace(md, "# slide 2", "# slide 2" + newline + "@bg image=bg.png motion=pan-left dur=12 margin=0.1 blur=4" + newline + "@fg text=""Q&A"" at=0.8,0.1 size=40 from=1");
            hasFf = hasTool("ffmpeg");
            if hasFf
                system(sprintf('ffmpeg -y -v error -f lavfi -i testsrc=size=640x360:rate=10 -t 2 -pix_fmt yuv420p "%s"', fullfile(tc.Dir, "clip.mp4")));
                md = replace(md, "# slide 3", "# slide 3" + newline + "@bg video=clip.mp4");
            end
            md = replace(md, "# slide 4", "# slide 4" + newline + "@bg none");
            writeText(cfg.scriptFile, md);
            cfg.sceneBgFile = fullfile(tc.Dir, "def.png"); cfg.sceneBgColor = "#203040";
            n = pdfinfo(cfg.pdfFile).NumPages;
            [S, T] = asl.readScript(cfg.scriptFile, n, cfg.outDir);
            tc.verifyEqual(sum(ismember(T.kind, ["bg", "fg"])), 3 + hasFf);
            [tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir);
            tc.verifyFalse(any(contains(msgs, "見つかりません")), strjoin(msgs, newline));
            s2 = tl.slides{2};
            bg = s2.fx.scene{1}; fg = s2.fx.scene{2};
            tc.verifyEqual(bg.kind, "bg"); tc.verifyTrue(startsWith(bg.image, "media/scene/bg-"));
            tc.verifyTrue(isfile(fullfile(viewerDir, bg.image)));
            tc.verifyEqual(fg.kind, "fg"); tc.verifyEqual(string(fg.text), "Q&A");
            tc.verifyGreaterThanOrEqual(s2.nSteps, 1);
            tc.verifyEqual(s2.cb(3), 0.8 * s2.cbImg(3), AbsTol=1e-9);                 % margin=0.1 で縮める (中心はそのまま)
            tc.verifyEqual(s2.cb(1) + s2.cb(3) / 2, s2.cbImg(1) + s2.cbImg(3) / 2, AbsTol=1e-9);
            tc.verifyEqual(tl.slides{1}.cb, tl.slides{1}.cbImg);                      % 余白の設定が 0 なら縮めない
            tc.verifyTrue(startsWith(tl.config.sceneBgFile, "media/scene/def-"));       % 設定のファイルはコピーした先 (この PC のパスを書かない)
            tc.verifyEqual(tl.config.sceneBgKind, "image");
            tc.verifyEqual(tl.config.sceneBgColor, "#203040");
            tc.verifyTrue(tl.slides{4}.fx.scene{1}.none);
            tc.verifyTrue(ismember("scene", string(tl.config.plugins)));
            if hasFf
                v = tl.slides{3}.fx.scene{1}.video;
                tc.verifyTrue(endsWith(v, ".webm") && isfile(fullfile(viewerDir, v)), v);  % 発表窓は MP4 (H.264) を再生できないので WebM に
            end
            html = string(fileread(fullfile(viewerDir, "index.html"), Encoding="UTF-8"));
            tc.verifyTrue(contains(html, "plugins/scene/page.css") && contains(html, "plugins/scene/page.js"));
        end

        function quizAndBranch(tc)
            % クイズ・分岐 (plugins/quiz、0.12.0): 段階を 1 つ足して出す、choices と answer の検査、@branch / @goto の行き先
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            md = string(fileread(cfg.scriptFile, Encoding="UTF-8"));
            md = replace(md, "# slide 2", "# slide 2" + newline + "@quiz id=q1 q=""PSNR の単位は？"" choices=""dB|%|秒"" answer=1 right=""やったね""" + newline + ...
                "@branch on=q1 correct=next wrong=slide:4" + newline + "@quiz id=bad q=""x"" choices=""一つだけ""");
            md = replace(md, "# slide 3", "# slide 3" + newline + "@goto slide:5 when=q1.correct" + newline + "@goto slide:99");
            writeText(cfg.scriptFile, md);
            n = pdfinfo(cfg.pdfFile).NumPages;
            [S, T] = asl.readScript(cfg.scriptFile, n, cfg.outDir);
            steps0 = asl.buildSteps(S, asl.pointerOnly(S, string(fullfile(cfg.outDir, "slides", compose("slide%02d.png", (1:n)'))), cfg), T(~ismember(T.kind, ["quiz", "branch", "goto"]), :));
            [tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir);
            q = tl.slides{2}.fx.quiz;
            tc.verifyNumElements(q, 2);                                       % 問題 1 つ (choices が 1 つのものは落とす) + 分岐
            tc.verifyEqual(q{1}.id, "q1"); tc.verifyEqual(string(q{1}.choices), ["dB" "%" "秒"]); tc.verifyEqual(q{1}.answer, 1);
            tc.verifyEqual(q{1}.from, steps0(2).nSteps + 1);                  % 既定: 印と @cue の段階の次
            tc.verifyEqual(tl.slides{2}.nSteps, steps0(2).nSteps + 1);
            tc.verifyEqual(q{2}.kind, "branch"); tc.verifyEqual(q{2}.wrong, "slide:4");
            tc.verifyTrue(any(contains(msgs, "choices は 2〜9 個")));
            tc.verifyTrue(any(contains(msgs, "行き先が分かりません") & contains(msgs, "slide:99")));
            g = tl.slides{3}.fx.quiz;
            tc.verifyEqual(g{1}.kind, "goto"); tc.verifyEqual(g{1}.to, "slide:5"); tc.verifyEqual(string(g{1}.when), "q1.correct");
            tc.verifyTrue(ismember("quiz", string(tl.config.plugins)));
            tc.verifyEqual(tl.config.quizLock, true); tc.verifyEqual(tl.config.quizAutoSec, 6);
        end

        function learningAndCourse(tc)
            % 学習の記録・修了証 (0.19.0): 正解するまで進めない・解説 (quiz)、@course / @summary (course)、公開鍵だけを資料に入れる
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            n = pdfinfo(cfg.pdfFile).NumPages;
            tc.assumeGreaterThanOrEqual(n, 4);
            md = string(fileread(cfg.scriptFile, Encoding="UTF-8"));
            md = replace(md, "# slide 1", "# slide 1" + newline + "@course id=dsp2026 title=""ディジタル信号処理"" submit=""https://gakumu.example.ac.jp/q/1""");
            md = replace(md, "# slide 2", "# slide 2" + newline + "@quiz id=q1 q=""単位は？"" choices=""dB|%"" answer=1 pass=yes explain=slide:" + n + newline + ...
                "@quiz id=q2 q=""x"" choices=""a|b"" answer=1 explain=slide:2" + newline + "@quiz id=t1 q=""y"" choices=""a|b"" answer=2 group=final");
            md = replace(md, "# slide 3", "# slide 3" + newline + "@summary test=final pass=60" + newline + "@course title=""no id"" forms=""https://old.example/x""");
            writeText(cfg.scriptFile, md);
            pub = fullfile(tc.Dir, "k_public.json"); priv = fullfile(tc.Dir, "k_private.json");
            writeText(pub, "{""type"":""asl-cert-public-key"",""version"":1,""kid"":""ab12"",""alg"":""ECDH-P256"",""spki"":""TUZr""}");
            writeText(priv, "{""type"":""asl-cert-private-key"",""version"":1,""kid"":""ab12"",""pkcs8"":""c2VjcmV0""}");
            cfg.certKeyFile = pub;
            [S, T] = asl.readScript(cfg.scriptFile, n, cfg.outDir);
            [tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir);
            q = tl.slides{2}.fx.quiz;
            tc.verifyEqual(q{1}.explain, "slide:" + n); tc.verifyEqual(string(q{1}.pass), "yes");
            tc.verifyFalse(isfield(q{2}, "explain"));                         % 自分のスライドは解説にできない
            tc.verifyTrue(any(contains(msgs, "クイズのスライド自身")));
            tc.verifyEqual(q{3}.group, "final");
            c = tl.slides{1}.fx.course{1};
            tc.verifyEqual(c.id, "dsp2026"); tc.verifyEqual(c.submit, "https://gakumu.example.ac.jp/q/1");
            tc.verifyEqual(tl.slides{3}.fx.course{2}.submit, "https://old.example/x");   % 前の名前 forms= も読む
            tc.verifyFalse(isfield(tl.slides{3}.fx.course{2}, "forms"));
            sm = tl.slides{3}.fx.course{1};
            tc.verifyEqual(sm.kind, "summary"); tc.verifyEqual(sm.test, "final"); tc.verifyEqual(sm.pass, 60);
            tc.verifyEqual(tl.slides{3}.nSteps, sm.from);
            tc.verifyTrue(any(contains(msgs, "@course に id=")));
            tc.verifyEqual(tl.config.certKey, "TUZr"); tc.verifyEqual(tl.config.certKid, "ab12");
            tc.verifyEqual(tl.config.certKeyFile, "");                        % この PC のパスは書かない
            tc.verifyEqual(tl.config.quizPass, false); tc.verifyEqual(tl.config.certScore, false);
            tc.verifyEqual(tl.config.courseAskId, "start"); tc.verifyEqual(tl.config.courseInOrder, true);
            tc.verifyEqual(tl.config.courseMinSec, 0); tc.verifyEqual(tl.config.certSeen, true);
            tc.verifyEqual(tl.config.quizShuffle, false); tc.verifyEqual(tl.config.certDuration, true);
            tc.verifyTrue(ismember("course", string(tl.config.plugins)));
            html = string(fileread(fullfile(viewerDir, "index.html"), Encoding="UTF-8"));
            tc.verifyTrue(contains(html, "plugins/course/cert.js") && contains(html, "plugins/course/page.js"));
            tc.verifyFalse(contains(fileread(fullfile(viewerDir, "timeline.json")), "c2VjcmV0"));
            cfg.certKeyFile = priv;                                            % 秘密鍵は資料に入れない
            [tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir);
            tc.verifyEqual(tl.config.certKey, ""); tc.verifyTrue(any(contains(msgs, "秘密鍵")));
            tc.verifyFalse(contains(fileread(fullfile(viewerDir, "timeline.json")), "c2VjcmV0"));
        end

        function certificateCodes(tc)
            % 修了証のコード (0.19.0): 鍵を作る → コードを作る (学生の側と同じ cert.js) → 回答の表 (Excel と学務情報システムの CSV) から開いて表にする
            kd = fullfile(tc.Dir, "keys");
            [pubFile, privFile] = asl.certKeys(kd, "dsp2026", Passphrase="合言葉");
            tc.verifyTrue(isfile(pubFile) && isfile(privFile));
            if ~ispc, [~, m] = system(sprintf('stat -c %%a "%s"', privFile)); tc.verifyEqual(strtrim(string(m)), "600"); end
            pub = jsondecode(fileread(pubFile));
            f = @(sid, c) struct(sid=sid, course=struct(id="dsp2026", hash=4660), score=struct(correct=c, total=10, pass=60), time="2026-10-23T05:12:00.000Z", ...
                seen=struct(seen=c + 4, total=14));
            a = string(asl.certRun("seal", struct(fields=f("F25A001X", 8), pub=pub)));
            b = string(asl.certRun("seal", struct(fields=f("F25A002Y", 5), pub=pub)));
            tc.verifyTrue(startsWith(a, "ASL1-")); tc.verifyNotEqual(a, b);
            bad = extractBefore(a, strlength(a) - 2) + "Z" + extractAfter(a, strlength(a) - 1);
            if bad == a, bad = extractBefore(a, strlength(a) - 2) + "Y" + extractAfter(a, strlength(a) - 1); end
            C = {"学生所属", "在籍番号", "学生氏名", "解答日時", "回答";       % 表 (Excel) でも読める (見出しの語が合えば)
                 "架空", "F25A001X", "新潟 太郎", "2026/10/23 14:05", a;
                 "架空", "F25A002Y", "新潟 花子", "2026/10/23 14:06", b;
                 "架空", "F25A009Z", "他人", "2026/10/23 14:07", a;
                 "架空", "F25A003Z", "打ち間違い", "2026/10/23 14:08", bad};
            x = fullfile(tc.Dir, "answers.xlsx"); writecell(C, x);
            T = asl.openCertCodes(x, privFile, Passphrase="合言葉");
            tc.verifyEqual(T.status, ["ok"; "ok"; "ok"; "tampered"]);
            tc.verifyEqual(T.sid(1:3), ["F25A001X"; "F25A002Y"; "F25A001X"]);
            tc.verifyEqual(T.account(1:3), ["match"; "match"; "check"]);   % 回答の在籍番号とコードの在籍番号
            tc.verifyEqual(T.points(1:2), [80; 50]); tc.verifyEqual(T.passed(1:2), [1; 0]);
            tc.verifyEqual(T.seen(1:2), [12; 9]); tc.verifyEqual(T.slides(1:2), [14; 14]);   % 見たスライド / まとめまでの枚数
            tc.verifyTrue(contains(T.notes(3), "sameCodeOthers"));           % 人のコードを写した
            tc.verifyEqual(T.listedSid(2), "F25A002Y"); tc.verifyEqual(T.name(2), "新潟 花子");
            tc.verifyEqual(T.time(1), datetime(2026, 10, 23, 5, 12, 0, TimeZone="UTC"));
            tc.verifyError(@() asl.openCertCodes(x, privFile, Passphrase="違う"), "asl:certOpen");
            tc.verifyError(@() asl.openCertCodes(x, pubFile), "asl:certKey");    % 公開鍵では開けない
            T2 = asl.openCertCodes(b, privFile, Passphrase="合言葉");          % コードだけでも
            tc.verifyEqual(T2.sid, "F25A002Y");
            % 学務情報システムの小テストの CSV (Shift_JIS、1 行目は題・2 行目は空・3 行目が見出し、在籍番号の列で照らし合わせる)
            L = ["小テスト, 架空の科目,演習課題（１）,,", ",,,,", ...
                 "学生所属,""""""在籍番号"""""",""""""学生氏名"""""",""""""状況"""""",""""""解答日時"""""",点数,""""""正解数"""""",設問,”回答”", ...
                 "架空学部,F25A001X,新潟 太郎,提出済,2026/10/8 21:46,80,8,コードを貼り付け," + a, ...
                 "架空学部,F25A009Z,新潟 次郎,提出済,2026/10/8 22:01,60,6,コードを貼り付け," + a];
            g = fullfile(tc.Dir, "EnqueteAnswerStatusCsvExport.csv");
            fid = fopen(g, "w", "n", "Shift_JIS"); fprintf(fid, "%s\r\n", L); fclose(fid);
            G = asl.openCertCodes(g, privFile, Passphrase="合言葉");
            tc.verifyEqual(G.row, [4; 5]);                                     % ファイルの行のまま
            tc.verifyEqual(G.listedSid, ["F25A001X"; "F25A009Z"]); tc.verifyEqual(G.name(1), "新潟 太郎");
            tc.verifyEqual(G.submitted(1), "2026/10/8 21:46");
            tc.verifyEqual(G.account, ["match"; "check"]);                     % 在籍番号の列とコードの在籍番号
            tc.verifyTrue(contains(G.notes(2), "sameCodeOthers"));
            tc.verifyEqual(G.serverScore, [80; 60]); tc.verifyEqual(G.serverCorrect, [8; 6]);   % 提出先が採点した点
        end

        function learningRecordFiles(tc)
            % 発表窓 (MATLAB) の学習の記録: ページの頼み (load / save) を asl.learningDir のファイルにする。中身はログに残さない
            d = fullfile(tc.Dir, "learning");
            old = getenv("ASL_LEARNING_DIR"); setenv("ASL_LEARNING_DIR", d);
            tc.addTeardown(@() setenv("ASL_LEARNING_DIR", old));
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            P = asl.Presenter(viewerDir, cfg, Open=false);
            tc.addTeardown(@() delete(P));
            r = P.onCourse(struct(id="course", name="save", data=struct(key="asl-learning/dsp2026/F25A001X", value="{""v"":1}")));
            tc.verifyEqual(r, struct(id="course", name="save"));             % 返すのは名前だけ (ログ・アプリに中身を渡さない)
            f = fullfile(d, "asl-learning_dsp2026_F25A001X.json");
            tc.verifyEqual(string(fileread(f)), "{""v"":1}");
            if ~ispc, [~, m] = system(sprintf('stat -c %%a "%s"', f)); tc.verifyEqual(strtrim(string(m)), "600"); end
        end

        function pageLogicInNode(tc)
            % ページ側 (クイズ・学習の記録・修了証のコード・集計) のテスト tests/js/*.test.js を node で (node が無ければ飛ばす)
            tc.assumeTrue(hasTool("node"), "node がありません");
            root = fileparts(fileparts(mfilename("fullpath")));
            js = dir(fullfile(root, "tests", "js", "*.test.js"));
            files = strjoin(compose('"%s"', string(fullfile({js.folder}, {js.name}))), " ");
            [st, out] = system("node --test " + files);
            tc.verifyEqual(st, 0, out);
        end

        function presetPlugin(tc)
            % 宣言だけのプラグイン (0.13.0): 利用者のフォルダの見本のテーマを @theme で展開。コードは持てない、組み込みと重なる語は使わない
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            root = fileparts(fileparts(mfilename("fullpath")));
            ud = fullfile(tc.Dir, "userplugins");
            old = getenv("ASL_PLUGINS_DIR"); setenv("ASL_PLUGINS_DIR", ud);
            tc.addTeardown(@() restorePlugins(old));
            mkdir(ud); copyfile(fullfile(root, "samples", "plugins", "example-theme"), fullfile(ud, "example-theme")); fileattrib(fullfile(ud, "example-theme"), "+w", "", "s");
            mkdir(fullfile(ud, "sneaky"));                                    % コードを書いても使わない
            writeText(fullfile(ud, "sneaky", "plugin.json"), "{""id"":""sneaky"",""type"":""code"",""directives"":[""sneak""],""matlab"":""evil"",""page"":{""js"":[""x.js""]},""presets"":{""a"":[""bg color=#111""]}}");
            mkdir(fullfile(ud, "clash"));                                     % 組み込みと同じ語は使わない
            writeText(fullfile(ud, "clash", "plugin.json"), "{""id"":""clash"",""type"":""preset"",""directives"":[""chart""],""presets"":{}}");
            P = tc.verifyWarning(@() asl.plugins(Refresh=true), "asl:pluginCode");
            asl.pluginFor();
            u = P([P.id] == "example-theme");
            tc.verifyNumElements(u, 1); tc.verifyFalse(u.builtin); tc.verifyEqual(u.type, "preset");
            tc.verifyClass(asl.pluginFor("theme"), "asl.PresetPlugin");
            sn = P([P.id] == "sneaky"); tc.verifyEmpty(sn.js); tc.verifyEqual(sn.matlab, "");
            tc.verifyFalse(any([P.id] == "clash"));
            [js] = asl.webScripts(); tc.verifyFalse(any(contains([js.rel], "sneaky")));
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            md = string(fileread(cfg.scriptFile, Encoding="UTF-8"));
            md = replace(md, "# slide 2", "# slide 2" + newline + "@theme title text=""ようこそ""");
            md = replace(md, "# slide 3", "# slide 3" + newline + "@theme qa" + newline + "@theme nosuch");
            writeText(cfg.scriptFile, md);
            [S, T] = asl.readScript(cfg.scriptFile, pdfinfo(cfg.pdfFile).NumPages, cfg.outDir);
            [tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir);
            sc = tl.slides{2}.fx.scene;
            tc.verifyEqual(sc{1}.kind, "bg"); tc.verifyTrue(startsWith(sc{1}.image, "media/scene/bg-gradient-"));
            tc.verifyTrue(isfile(fullfile(viewerDir, sc{1}.image)));        % 画像はプラグインのフォルダから
            tc.verifyEqual(string(sc{2}.text), "ようこそ");                  % {text} に引数
            tc.verifyLessThan(tl.slides{2}.cb(3), tl.slides{2}.cbImg(3));   % margin も効く
            kinds3 = cellfun(@(e) string(e.kind), tl.slides{3}.enter);
            tc.verifyTrue(any(kinds3 == "expr"));                             % 本体の語 (@expr) にも展開できる
            tc.verifyTrue(any(contains(msgs, "nosuch") & contains(msgs, "あるもの")));
            tc.verifyFalse(ismember("example-theme", string(tl.config.plugins)));   % ページには要らない (組み込みの scene が描く)
        end

        function addonPluginsAndCharacters(tc)
            % アドオン (SlideCore 0.19.0 の slc.addons): plugins/ と characters/ を利用者のものと同じ扱いで読む。
            % ページの JS は使わない、組み込みとは別 (builtin=false)、apps に AnimatedSlide がないアドオンは読まない
            import matlab.unittest.fixtures.EnvironmentVariableFixture
            root = fileparts(fileparts(mfilename("fullpath")));
            lab = slc.newAddon("lab", Folder=tc.Dir, Apps="AnimatedSlide");
            other = slc.newAddon("vsonly", Folder=tc.Dir, Apps="VoicedSlide");
            copyfile(fullfile(root, "samples", "plugins", "example-theme"), fullfile(lab, "plugins", "example-theme"));
            mkdir(fullfile(lab, "plugins", "sneaky"));
            writeText(fullfile(lab, "plugins", "sneaky", "plugin.json"), "{""id"":""sneaky"",""type"":""code"",""directives"":[""sneak""],""page"":{""js"":[""x.js""]},""presets"":{}}");
            copyfile(fullfile(root, "characters", "msip"), fullfile(lab, "characters", "labmascot"));
            copyfile(fullfile(root, "characters", "msip"), fullfile(other, "characters", "vsmascot"));
            tc.addTeardown(@() reloadAll());                % 環境変数を戻した後に読み直す (後始末は後から足したものが先)
            tc.applyFixture(EnvironmentVariableFixture("SLC_ADDONS", strjoin([lab, other], pathsep)));
            tc.applyFixture(EnvironmentVariableFixture("SLC_ADDONS_DIR", fullfile(tc.Dir, "noimports")));
            tc.applyFixture(EnvironmentVariableFixture("ASL_PLUGINS_DIR", fullfile(tc.Dir, "nouser")));
            slc.addons(Refresh=true);
            P = tc.verifyWarning(@() asl.plugins(Refresh=true), "asl:pluginCode");
            u = P([P.id] == "example-theme");
            tc.verifyNumElements(u, 1);
            tc.verifyFalse(u.builtin); tc.verifyEqual(u.type, "preset"); tc.verifyEqual(u.addon, "lab");
            sn = P([P.id] == "sneaky"); tc.verifyEmpty(sn.js); tc.verifyEqual(sn.type, "preset");
            tc.verifyEqual(unique([P([P.builtin]).addon]), "", "組み込みはアドオンではない");
            js = asl.webScripts(); tc.verifyFalse(any(contains([js.rel], "sneaky")));
            L = asl.listCharacters();
            tc.verifyTrue(any(L.id == "labmascot" & ~L.builtin));
            tc.verifyFalse(any(L.id == "vsmascot"), "VoicedSlide だけのアドオンは読まない");
        end

        function matlabPlugin(tc)
            % MATLAB のコードのプラグイン (0.14.0): 許可するまで使わない、書き出しで render の絵、発表中の出来事で描き直す、コードが変わったら許可が消える
            tc.assumeTrue(hasTool("pdftoppm"), "pdftoppm がありません");
            root = fileparts(fileparts(mfilename("fullpath")));
            ud = fullfile(tc.Dir, "userplugins");
            old = getenv("ASL_PLUGINS_DIR"); setenv("ASL_PLUGINS_DIR", ud);
            prefOld = getpref("AnimatedSlide", "approvedPlugins", struct());
            tc.addTeardown(@() restorePlugins(old));
            tc.addTeardown(@() setpref("AnimatedSlide", "approvedPlugins", prefOld));
            mkdir(ud); copyfile(fullfile(root, "samples", "plugins", "live-poll"), fullfile(ud, "live-poll")); fileattrib(fullfile(ud, "live-poll"), "+w", "", "s");   % ツールボックスで入れた写しは読み取り専用
            asl.plugins(Refresh=true); asl.pluginFor();
            asl.pluginApproval("live-poll", "revoke");
            [cfg, viewerDir] = makeDemo(Dir=tc.Dir, Open=false);
            md = string(fileread(cfg.scriptFile, Encoding="UTF-8"));
            md = replace(md, "# slide 1", "# slide 1" + newline + "@quiz id=q1 q=""単位は？"" choices=""dB|%|秒"" answer=1" + newline + "@livepoll on=q1 labels=""dB|%|秒"" at=0.55,0.15,0.4,0.6");
            writeText(cfg.scriptFile, md);
            [S, T] = asl.readScript(cfg.scriptFile, pdfinfo(cfg.pdfFile).NumPages, cfg.outDir);
            [tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir);
            tc.verifyTrue(any(contains(msgs, "live-poll") & contains(msgs, "許可されていない")));   % 許可するまで使わない
            tc.verifyFalse(isfield(tl.slides{1}.fx, "live"));
            tc.verifyFalse(asl.pluginApproval("live-poll"));
            asl.pluginApproval("live-poll", "approve"); asl.pluginFor();
            tc.verifyTrue(asl.pluginApproval("live-poll"));
            [tl, msgs] = asl.exportViewer(cfg, S, T, viewerDir);
            tc.verifyFalse(any(contains(msgs, "live-poll")), strjoin(msgs, newline));
            L = tl.slides{1}.fx.live;
            tc.verifyEqual(L{1}.plugin, "live-poll"); tc.verifyTrue(isfile(fullfile(viewerDir, L{1}.image)));   % render の絵 (ブラウザ版の代わり)
            tc.verifyTrue(ismember("live", string(tl.config.plugins)));
            tc.verifyTrue(contains(fileread(fullfile(viewerDir, "index.html")), "plugins/live/page.js"));
            % 発表中: クイズの答え → 描き直して live の show (窓は開かないので、描いた PNG の数で見る)
            P = asl.Presenter(viewerDir, cfg, Open=false);
            tc.verifyNumElements(P.Live.Plugins, 1);
            P.Live.dispatch("start");
            P.Live.dispatch("answer", struct(quiz="q1", choice=2, correct=false, auto=false, sec=1));
            P.Live.dispatch("answer", struct(quiz="q1", choice=2, correct=false, auto=false, sec=1));
            tc.verifyEqual(P.Live.Api.Count, 2);                              % 答えのたびに描き直す
            pngs = dir(fullfile(viewerDir, "media", "live", "live-" + regexprep(string(L{1}.key), '[^\w\-]', "_") + "-*.png"));
            tc.verifyNumElements(pngs, 2);
            delete(P);
            % コードを直すと許可は消える (もう一度確認する)
            f = fullfile(ud, "live-poll", "livePollPlugin.m");
            writeText(f, [string(fileread(f)); "% changed"]);
            tc.verifyFalse(asl.pluginApproval("live-poll"));
        end
    end
end

function reloadAll()
slc.addons(Refresh=true);
asl.plugins(Refresh=true);
asl.pluginFor();
end

function restorePlugins(old)
setenv("ASL_PLUGINS_DIR", old);
asl.plugins(Refresh=true);
asl.pluginFor();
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
