function cfg = defaultConfig()
% DEFAULTCONFIG  AnimatedSlide の設定の既定値 (slc.defaultConfig に項目を足す)
%
%   cfg = asl.defaultConfig()
%
%   VoicedSlide の設定 (pdfFile, scriptFile, outDir, ttsEngine, pointerMode, …) をそのまま持ち、
%   登場する人 (役と声)・読み上げ・相棒・ビューワー・記録と配布の項目を加える。project.json は平らな構造体のまま。
%   ここに項目を足したら、必ず AnimatedSlideApp の設定の画面 (buildSettingsTab の items) にも足す
%   (アプリで設定できない値は置かない。テスト settingsCoverConfig が見る)。

cfg = slc.defaultConfig();
cfg.pointerMode = "semi";                      % セリフの [*語] を段階 (Space で送る) にする
cfg.pptxFile    = "";                          % 入力 pptx (ノートがセリフと @ 行。PowerPoint で PDF にする。asl.readPptx / slc.pptxToPdf。0.32.0)
cfg.scriptFrom  = "auto";                      % セリフの元: "auto" (TeX・pptx に書いたセリフがあればそれ。アプリでは表示だけ) / "script" (台本 .md。アプリで編集する。0.33.0)

% --- 登場する人 (役: メイン = プレゼンター、サブ = アシスタント。0.24.0。asl.roles) ---
% 姿と声は役ごとに独立。姿を出さなくても声だけ割り当てられる
cfg.mainChar       = "";                       % メインの姿: キャラクターの id (マスコット / 似顔絵 (線画) / 似顔絵 (生成))。"" = 出さない
cfg.mainVoice      = "live";                   % メインの声: "live" (自分で話し、キーで送る) / "takes" (VoicedSlide の吹き込みを流して自動で進む)
                                               %   / "synth" (音声合成 = 設定の「声 (音声合成)」の ttsEngine・voice で読み、自動で進む)
cfg.mainPos        = "outleft";                % メインの位置 (サブと反対側の黒帯が既定)
cfg.mainScale      = 0.5;                      % メインの大きさ (画面の高さに対する比率)
cfg.mainAppear     = "always";                 % メインの姿を出すスライド: "always" / "char" (台本の @char main のあるスライドだけ。ほかは声だけ。0.26.0)
cfg.buddyChar      = "msip";                   % サブの姿: キャラクターの id。"" = 出さない
cfg.buddyVoice     = "synth";                  % サブの声: "synth" (charVoiceEngine・charVoice。空ならメインと同じ) / "none" (吹き出しだけ。質問もしない)
cfg.buddyAsks      = false;                    % サブが数枚ごと (studentEvery) に学生の代わりに質問する (メインが自分で話すとき)
cfg.studentEvery   = 2;                        % 何枚ごとに質問するか (2 枚目から)
cfg.charPos        = "outright";               % サブの位置: "left" / "right" / "center" / "outright" / "outleft" (スライドの外の黒帯。黒帯が無ければ right / left) / "x,y" (ページ比率。足元)
cfg.charScale      = 0.5;                      % サブの大きさ (画面の高さに対する比率。キャンバス 800 px の高さが画面の高さ × この値)
cfg.charBackdrop   = "on";                     % キャラクターの後ろに明るい楕円 (縁をぼかす) を置く: "on" / "off" (黒帯・暗いスライドで見やすく)
cfg.charVoiceEngine = "";                      % サブの声の音声合成 ("" = cfg.ttsEngine と同じ)
cfg.charVoice      = "";                       % サブの声の名前 ("" = cfg.voice と同じ。pyopenjtalk なら mei / m001、Kokoro なら声の id)
cfg.charRate       = 1.1;                      % サブの話速
cfg.sayMode        = "both";                   % セリフの出し方: "tts" (声) / "bubble" (吹き出し) / "both"
cfg.charPersonality = "";                      % サブの性格 (質問・相棒の口調。空なら character.json の personality)

% --- 読み上げ (メインの声が吹き込み・音声合成のとき) ---
cfg.narrationAuto  = true;                     % 読み終えたら次のスライドへ自動で進む
cfg.narrationGap   = 1.0;                      % 次のスライドへ進むまでの間 (秒)
cfg.narrationLock  = false;                    % 読み終えるまで先に進めない (学習用。戻るのはできる)
cfg.narrationSkipSilent = false;               % セリフの無いスライドは飛ばす (セリフ付きだけを見せる)
cfg.narrationHoldSilent = false;               % セリフの無いスライドでは止まる (キーで進む。発表者が自分で話すスライド。0.41.0)
cfg.takesDir       = "";                       % 吹き込みのフォルダ (slideNN.wav・slideNN_clicks.csv。空なら <outDir>/takes = VoicedSlide と同じ出力先なら共通)
cfg.takeWords      = true;                     % 吹き込みを PC の中で文字起こしして [*語] の時刻を合わせる (whisper.cpp があるとき。無ければ文字数の比)

% --- 相棒 (chat): 話しかけに答える。文字起こし・LLM・音声合成はすべて PC の中 ---
cfg.companionModel = "";                       % 相棒の LLM (Ollama のモデル。"" なら cfg.llmModel、それも無ければ PC にある最小のモデル)
cfg.companionAsrModel  = "";                   % 相棒の文字起こしのモデル (whisper.cpp の ggml-*.bin。"" なら models の small → base)
cfg.companionStyle = "friendly";               % 相棒の口調: "friendly" / "calm" / "energetic" (性格は charPersonality)
cfg.companionVoice = true;                     % 返事を声でも出す (false = 吹き出しだけ)
cfg.companionPauseSec  = 0.7;                  % 発表者がこれだけ黙ったら、話し終えたと見なして聞き取る (秒)
cfg.companionChunkMaxSec = 12;                 % 1 回に聞き取る長さの上限 (秒)
cfg.companionSaveTranscript = false;           % 発表者の文字起こしを <outDir>/transcript_<日付>.txt に残す (既定は残さない)
cfg.companionLogText   = false;                % 会話の本文をアプリのログにも出す (既定は件数だけ)
cfg.ollamaUrl          = "http://localhost:11434";   % 相棒の LLM (localhost 以外は使わない)

% --- ビューワー (発表画面) ---
cfg.viewerMonitor  = 2;                        % 発表窓を出すモニタ (ないときは 1)
cfg.subtitle       = "off";                    % 字幕: "off" / "character" (代理モードの読み上げ) / "script" (読み上げの無いとき、台本のセリフを段階ごとに出す)
cfg.subMaxChars    = 40;                       % 字幕 1 枚の文字数の上限 (日本語。超える文は「、」などで分けて順に出す。0 なら分けない)
cfg.subMaxCharsEn  = 80;                       % 同じく英語 (単語の途中では切らない)
cfg.subRate        = 8;                        % 台本の字幕を送る速さ (日本語。1 秒に読む文字数。分けた字幕を文字数 ÷ これの秒で次へ)
cfg.subRateEn      = 15;                       % 同じく英語
cfg.pageLang       = "";                       % 発表画面の案内・キーの一覧の言語: "ja" / "en" ("" なら audioLang に合わせる)
cfg.slideOverview  = false;                    % スライドの一覧 (T キー・ブラウザ版は右上の ▦。縮小図をクリックするとそのスライドへ。0.46.0)
cfg.logo           = "bottomleft";             % 発表画面のロゴ (MSIP Lab): "off" / "bottomleft" / "bottomright" / "topright"
cfg.logoOpacity    = 0.75;                     % ロゴの濃さ (0〜1)
cfg.logoFile       = "";                       % 別のロゴを使うとき (PNG。"" なら resources/logomsiplab.png)

% --- 記録と配布 ---
cfg.recordSession  = true;                     % 発表中のイベント (枚・段階・クリック・動作) を JSONL に残す
cfg.recordWidth    = 1280;                     % 発表の録画 (asl.recordPresentation) の大きさ
cfg.recordHeight   = 720;
cfg.recordFps      = 30;                       % 録画のフレームレート
cfg.recordMaxSec   = 1800;                     % 録画の上限 (秒。読み終えなくてもここで止める)
cfg.recordHtml     = true;                     % 録画と一緒に、代理モードの 1 ファイルの HTML も作る (<出力先>/<題名>.html)
cfg.distTitle      = "";                       % 題名: 動画・配布物のファイル名と題 (空なら PDF の名前。asl.distName)
cfg.distAslpres    = true;                     % ［配布用に書き出し］で作るもの: コンテンツファイル (.aslpres)
cfg.distFolder     = true;                     %   ブラウザで開くフォルダ
cfg.distSingle     = true;                     %   1 ファイルの HTML
cfg.distMp3        = true;                     %   1 ファイルの HTML の声を MP3 にする (ffmpeg が要る。無ければ WAV のまま)
cfg.distLock       = false;                    %   1 ファイルの HTML に閲覧用の合言葉を付ける (書き出すときに聞く。合言葉は保存しない。0.38.0)
% 組み込みのプラグインの設定 (plugin.json の settings。グラフの配色 chartPalette など。asl.pluginSettings)
[~, pd] = asl.pluginSettings();
for f = string(fieldnames(pd))'
    cfg.(f) = pd.(f);
end
end
