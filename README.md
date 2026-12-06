# AnimatedSlide

バージョン 1.0.0 (2026-12-06)

PDF のスライドと台本から、**アニメーションのキャラクター・吹き出し・声**を重ねて映す、MATLAB の**ライブ発表ビューワー**です。動画は書き出さず、アプリそのものを発表に使います。発表者が自分の声で話し、キーでスライドと「段階」を送ると、キャラクター「ミッピー」が表情や相づちで反応します。

VoicedSlide（スライド + セリフ → ナレーション動画）と共通の部品 **SlideCore**（台本の記法 `# slide N`・`[*語]`・`@en`、音声合成、ポインタの位置探し）の上に作っています。0.7.0 から VoicedSlide は要りません（作った資料を VoicedSlide で動画にするときは［🎞 VoicedSlide 用に書き出す］）。

> **GitHub のリポジトリは公開しています**（[msiplab/VoicedSlide](https://github.com/msiplab/VoicedSlide)・[msiplab/AnimatedSlide](https://github.com/msiplab/AnimatedSlide)・[msiplab/RefactoredSlide](https://github.com/msiplab/RefactoredSlide)・[msiplab/SlideCore](https://github.com/msiplab/SlideCore)）。姉妹のアプリ VoicedSlide・RefactoredSlide と、共通の部品 SlideCore です。

## 入れ方 (MATLAB を持っている人・持っていない人)

| 使う人 | 入れるもの | 起動 |
|---|---|---|
| **MATLAB を持っている** (かんたん) | ツールボックス: [Releases](https://github.com/msiplab/AnimatedSlide/releases) から `AnimatedSlide-<版>.mltbx` をダウンロードしてダブルクリック (SlideCore も入る。更新・削除は MATLAB の［アドオン］→［アドオンの管理］) | `AnimatedSlideApp` |
| **MATLAB を持っている** (開発者・最新の main) | AnimatedSlide と共通の部品 SlideCore を、同じ親フォルダに並べて取り出す (下のコマンド) | AnimatedSlide のフォルダで `AnimatedSlideApp` |
| **MATLAB を持っていない** | 単独アプリは公開していません。MATLAB Compiler を持つ人が `tools/buildApp` で作って渡せます。作り方と、受け取った人の入れ方は [MANUAL.md](MANUAL.md) の 3.1「単独アプリを自分で作る」「単独アプリを使う（受け取った人）」 | スタート メニューの AnimatedSlide |
| **発表を見るだけ** | 何も入れない。発表者から受け取った 1 ファイルの HTML・`.aslpres` (PWA・専用ビューワー) を開く | ダブルクリック |

git で取り出すとき:

```bash
git clone https://github.com/msiplab/AnimatedSlide.git
git clone https://github.com/msiplab/SlideCore.git     # 共通の部品。AnimatedSlide の隣 (同じ親フォルダ) に置く
```

```matlab
cd AnimatedSlide       % 取り出した AnimatedSlide のフォルダ
AnimatedSlideApp       % アプリが aslSetup を呼び、AnimatedSlide と隣の SlideCore (+slc) をパスに加える
```

git を使わないときは、GitHub の［Code］→［Download ZIP］で 2 つとも取り出し、フォルダの名前を `AnimatedSlide`・`SlideCore` に直して並べます。SlideCore は 0.19.0 以上が要ります。

どの形でも、PDF を画像にする Poppler (`pdftoppm`) などの外部のツールは、その PC に入れます。単独アプリでは、MATLAB のコードのプラグインと `@chart fn=` (MATLAB の関数で計算するグラフ) は使えません。配る人が共有フォルダを用意しているときの入れ方も含めて、詳しくは [MANUAL.md](MANUAL.md) の「3.1 入れ方」。

## 使い方

```matlab
AnimatedSlideApp               % アプリを起動 (アプリが aslSetup を呼び、AnimatedSlide と共通の部品 SlideCore (+slc) をパスに加える)
aslSetup                       % アプリを開かずに asl.* の関数を使うとき (MATLAB を起動するたびに。ツールボックスで入れたときは要らない)
AnimatedSlideApp("lecture.pdf")
```

GUI を使わない流れ（`samples/demo/makeDemo.m`）:

```matlab
[S, T] = asl.readScript("lecture_script.md", nSlides, outDir);   % セリフ table と @ 行
asl.exportViewer(cfg, S, T, fullfile(outDir, "viewer"));          % ページ・素材・timeline.json
P = asl.Presenter(fullfile(outDir, "viewer"), cfg);               % 発表窓 (uihtml)。→ / Space で送る
```

## できること (抜粋)

- **キャラクター**が隣で表情・しぐさ・吹き出し・声で反応する。台本の `@char` `@expr` `@say` `@cue` で指示
- **演出**: グラフを段階で出す `@chart`、スライドの外側の背景 (色・画像・動画とカメラワーク) `@bg` と前景 `@fg`、クリックで答える**クイズと分岐** `@quiz` `@branch`
- **学習の記録と修了証**: 在籍番号ごとに答えを記録し (PC の中だけ)、順に見る・正解するまで進めない・解説 → もう一度、講師の公開鍵で暗号化した**修了証のコード**と控えの PDF `@course` `@summary`。まとめテストとコードの提出は学務情報システムの小テストで (大学のサーバーで採点)。講師は［修了証の鍵と集計…］のページで鍵を作り、小テストの回答状況の CSV を表にする
- **プラグイン**で広げる: 宣言だけ (画像 + JSON) のもの `@theme` と、MATLAB のコードのもの (初めて使うときに確認)。作り方は [docs/PLUGINS.md](docs/PLUGINS.md)
- **メインとサブ**の 2 つの役に、姿 (マスコット・似顔絵) と声 (自分で話す・吹き込み・音声合成) を別々に。サブが学生の代わりに質問・相棒 (chat)。録画して MP4 に、ブラウザ・PWA・1 ファイルの HTML で配る

## 台本の記法 (VoicedSlide の .md に @ 行を足す)

```markdown
# slide 2
@char msip right scale=0.5                 <!-- キャラクターと位置 -->
@say 今日の流れを見ていきましょう。 mode=both   <!-- スライドに入った時のセリフ (声 / 吹き出し / 両方) -->
今日の内容です。まず[*ウェーブレット変換]を復習し、次に[*画像復元]を説明します。
@cue mark:1 expr=thinking act=point         <!-- 1 つ目の [*…] に達した (Space) ときの表情・動作 -->
@cue mark:2 say="ここが今日の山場です！" expr=surprised
@chart id=psnr kind=line data=sweep.csv x=sigma y=psnr,ssim build=series from=1 at=0.55,0.18,0.42,0.55   <!-- グラフ: CSV の列を段階で順に出す -->
```

`[*語]` 1 つが 1 つの「段階」になり、Space / → で順にポインタが出ます。位置の数字はページに対する比率 (0〜1) です。

## キャラクター

既成の **ミッピー**（`msip`）が入っています。MSIP Lab のロゴのマーク（立方体の 3 面をばらした青・緑・橙の 3 枚）をからだにし、顔は **M（まゆ）・S（横にした 1 つの S の 2 つの輪が両目。中にひとみの点）・I（鼻）・P（横にしてベロを出した口）** でできています。先の内側に曲がった小さな角つきで、頭がマークの上に直接乗り、短い足がマークの下からのぞくずんぐりした姿です。右手（こちらから見て左）には先が**人差し指の形の杖**を持ち（指さすときはこの杖でポインタの位置を指します）、反対側には先が**ハート**の**しっぽ**が曲線を描いて出ています。`tools/makeMsipCharacter.m` が図形から生成します。

マークは研究室のアニメーションと同じ 16 コマで動き、**ロゴの配置と閉じた箱を行き来します**。`act=spin` で 1 周を速回しします。

性格は「いたずらっ子だけど憎めない。無邪気で純粋。自信たっぷりに見えるけど少しおっちょこちょいで、本当は恥ずかしがり屋」。相棒として話すときの口調にも反映され、表情に `mischievous`（にやり）・`shy`（照れ）・`proud`（得意げ）・`oops`（しまった）があります。性格は「登場する人」タブの［性格］で、プロジェクトごとに書き換えられます。

**自分で描くこともできます**。アプリの「登場する人」タブ →［✏️ 新しく描く…］でお絵かきパッドが開きます。

- 部品ごとに描きます: からだ・あたま・目（ふつう / とじる / にっこり）・口（とじる / 半開き / 開く / 笑顔）・まゆ・左右のうで・おまけ（汗・メモ）。最低限 **からだ** と **あたま** があれば動きます（ない変種は基本の部品で代用）
- 下絵のガイド（顔の円・からだ・肩の軸）に合わせて描くと、うなずき・手振り・指さしが自然に回ります
- 手描きの絵をスキャン / 撮影した画像も［画像を取り込む…］で部品にできます（白い背景は透明に）
- 右の「できあがり」で表情・動作・口パクをその場で確かめられます
- 保存先は同期されないフォルダ（Linux: `~/.local/share/asl/characters`、Windows: `%LOCALAPPDATA%\asl\characters`）

**顔写真から似顔絵**も作れます（本人の顔に限ります。写真はこの PC の中だけで処理し、外に送らず保存もしません）。

- ［📷 写真から似顔絵（線画）…］: 顔を見つけて輪郭を線にした似顔絵（Computer Vision Toolbox）
- ［🎨 写真から似顔絵（生成）…］: 画像を編集する拡散モデル Qwen-Image-Edit-2511（Apache-2.0）でアニメ風の似顔絵（NVIDIA の GPU と Python の環境が要る。約 13〜20 分。入れ方はマニュアルの 3.5 節）。作る前の窓で乱数の種・生成の段数・眼鏡（写真のとおり / 外す）・指示に足す一言を選べます。口を開けた絵は元の口の幅に自動で合わせます。生成した似顔絵が舞台にいる間は、発表画面と録画の隅に「似顔絵: 写真から生成 AI (Qwen-Image-Edit-2511) で作成」と出ます
- どちらも口（閉じ・半開き・開き）とまばたきの目があり、話すと口が動きます

台本では `@char msip left scale=0.3` で枚ごとに変えられ、`@expr happy`・`@say こんにちは`・`@cue mark:1 act=point` で表情・セリフ・動作を指定します。重要なポイントでは体全体を使う `act=cheer`（跳んで手を振る）・`hop`・`wiggle`・`pose`（決めポーズ）が使えます。専門用語（英字の語・長いカタカナ）を言うときは自動で「きりっ」「きらきら」の目（表情 `keen`）になります。

## チュートリアル（beamer で書いた見本）

`docs/tutorial/animatedslide-tutorial.tex` は、AnimatedSlide の使い方を説明する beamer のスライドです。**この資料自体が AnimatedSlide で上演できるデモ**になっています（ミッピーが説明します）。`makeTutorialVideo` で、ミッピーが全部読む動画（MP4）にもなります。

```matlab
addpath docs/tutorial
makeTutorial                 % 組版 → 書き出し → 発表窓
AnimatedSlideApp("docs/tutorial/animatedslide-tutorial.tex")   % アプリから開く
```

セリフとキャラクターの演出は TeX の中に書きます。組版すると PDF に埋め込まれ、アプリが読み戻します（元が 1 つで済みます）。

```latex
\usepackage{aslnarration}
...
\begin{frame}{段階ごとの演出}
  \narration{段階ごとの演出は[*アットキュー|@cue]で書きます。}
  \aslchar{msip 0.89,0.97 scale=0.23}
  \aslcue{mark:1 expr=thinking act=point}
  ...
\end{frame}
```

| 命令 | 台本の `@` 行 |
|---|---|
| `\narration{…}` / `\narration[en]{…}` | セリフ（日本語 / 英語） |
| `\aslchar{msip right scale=0.5}` | `@char` |
| `\aslexpr{happy}` | `@expr` |
| `\aslsay[bubble]{…}` | `@say` |
| `\aslcue{mark:1 expr=… act=…}` | `@cue` |
| `\aslchart{id=… kind=… data=…}` | `@chart` |
| `\pointhere{名前}` | セリフの `[*@名前]` で指す位置 |

## 配布する (MATLAB の無い PC で見せる)

［📦 配布用に書き出し］（または `asl.exportPackage` / `asl.exportStandalone`）で、`<出力先>/dist/` に 3 つの形ができます。どれも**スライド送り・段階・ポインタ・ミッピーの表情としぐさ・吹き出し・合成済みの声と口パク・マークのアニメーション**が動きます。相棒 (chat) とマイクは MATLAB が要るので入りません。

| 形 | 開き方 | 向いている場面 |
|---|---|---|
| `名前.aslpres`（コンテンツファイル。zip） | 専用ビューワー / PWA / `AnimatedSlideApp("x.aslpres")` | 発表のファイルだけを渡す。中身は素材一式と `manifest.json` |
| `名前_web/`（フォルダ） | `index.html` をダブルクリック | USB メモリや共有フォルダで配る |
| `名前.html`（1 ファイル。画像と声を埋め込む） | ダブルクリック | メールや LMS で配る（チュートリアルで 9 MB） |

資料が何本もあるときは、共通のスクリプトを 1 つのサブフォルダにまとめられます: `asl.exportStandalone(viewerDir, "site/talk1.html", Shared="asl")` で `site/asl/`（共通の JS と CSS）、`site/talk1.html`、`site/talk1_files/`（その資料の素材）になります。資料を足すたびに同じ `Shared` で呼べば、共通部分は上書きされ、版を上げるときは `asl/` だけ入れ替えます。

**発表が何本もあって、一覧から選ばせたいとき**は `asl.exportSite("site", Add="talk1.aslpres", Title="講義 3 回目")` です。`site/index.html`（一覧）・`site/viewer/`（共通のビューワー = PWA）・`site/talks/*.aslpres` ができ、一覧で選ぶと `viewer/?open=../talks/…` が開きます。Web サーバー（研究室のサーバー・GitHub Pages・`python3 -m http.server`）に置いて使います。ビューワーの版を上げるときは `viewer/` だけ入れ替えます。

**専用ビューワー**は 2 つあります。

- **PWA（ブラウザだけで動く）**: `docs/pwa/` を Web サーバーに置く（研究室のサーバーなど。GitHub Pages を使うなら、リポジトリの Settings → Pages で `main` の `/docs` を公開して `https://msiplab.github.io/AnimatedSlide/pwa/`）。開いたページに `.aslpres` をドロップするか、`?open=<URL>` で直接開けます。Chrome / Edge の「アプリとしてインストール」で自分の窓を持つアプリになり、一度開けばオフラインでも動きます。`?open=` で開いた資料も取っておかれ、オフラインで同じ URL から開けます。中身は `tools/buildPwa.m` が `web/` から組み立てます（外部ライブラリなし。zip の展開もブラウザ内蔵の機能）
- **MATLAB Compiler の単独アプリ**: 公開はしていません。MATLAB Compiler を持つ発表者が、自分で `addpath tools; buildViewerApp` で `dist/viewer-app/AnimatedSlideViewer`（Windows なら `.exe`）を作って配ります。MATLAB の無い PC では同じ版の MATLAB Runtime が要ります。`AnimatedSlideViewer 名前.aslpres` か、起動してからファイルを選びます

## グラフ (@chart)

```markdown
@chart id=psnr kind=line data=sweep.csv x=sigma y=提案法,従来法 build=series from=2 at=0.46,0.20,0.52,0.64 xlabel=σ ylabel=PSNR title=復元の品質
@chart id=hist kind=bar fn=myHistogram build=points
```

- `data=` は CSV（1 行目が列名。台本・PDF・出力先のフォルダから相対）、`fn=` は MATLAB の関数（`T = fn(cfg, k)` で table か `struct(x, series)` を返す）。`x=` が横軸、`y=` がコンマ区切りの系列。
- `kind=line | bar | scatter`。`build=series`（系列を段階で順に出す。既定）/ `points`（点を順に）/ `none`。`from=` は最初に出す段階、`show=` は枠を出す段階。`at=x,y,w,h` はスライドの領域に対する比率。
- 発表中は点にマウスを重ねると値、凡例を押すと系列の表示を切り替え、`[` `]` で系列を強調。配布した HTML や PWA でも同じです。
- `param=fc values=0.5,1,2` で**パラメータを変えたグラフ**を値ごとに作っておき、発表中に ◀ ▶・スライダー・`[` `]` で切り替えます（`fn=` の関数は `T = fn(cfg, k, p)` で `p.fc` を受け取る。CSV なら `fc` の列で行を分ける）。ブラウザ版でも動きます。

## メインとサブ (役と声)

「登場する人」タブで、役ごとに**姿**と**声**を別々に選びます（姿と声は一対一ではありません）。舞台の縮図で姿をドラッグして位置を決め、［▶ 声を試す］で声を確かめられます。

| 役 | 言うこと | 姿 | 声 |
|---|---|---|---|
| **メイン**（プレゼンター） | スライドのセリフ | 出さない / マスコット / 似顔絵（線画） / 似顔絵（生成） | 自分で話す（キーで送る） / 吹き込み（VoicedSlide の録音） / 音声合成（読み終えたら次へ） |
| **サブ**（アシスタント） | `@say`・質問・相棒の返事 | 同じ | 音声合成 / 出さない |

- 姿を出さなくても声だけ割り当てられます（サブなら吹き出しの代わりに字幕）
- メインの姿は［メインの姿を出すスライド］で「台本に `@char main` のあるスライドだけ」にもできます
- サブの［学生の代わりに質問する］で、メインが自分で話すとき数枚ごとに質問します（Ollama があれば内容に合わせて）
- 発表中は **N** でメインの声、**M** でサブの声の on / off、**S** で字幕。音声合成で読むときは［読み終えるまで先に進めない］［セリフの無いスライドは飛ばす］も選べます。録画は［🎬 発表を録画する］

読み間違える語は、PDF の横の `<PDF 名>_dict.csv`（`from,to`）で読みを登録します（AnimatedSlide は「アニメーテッドスライド」）。音声の言語（日本語 / English）と字幕の言語も設定タブで選びます。**画面の言語**（ボタンやログの日本語 / English）は右上の［🌐］で選んで［↻ 開き直す］です（VoicedSlide と共通の設定）。英語のセリフは台本の `@en` 以降（TeX では `\narration[en]{…}`）です。

## 声と相棒 (音声合成・音声認識・chat)

キャラクターは**しゃべり**、**聞き**、**答え**ます。すべてこの PC の中だけで処理し、ネットワークには送りません。

| したいこと | 使うもの | この PC での実測 |
|---|---|---|
| キャラクターがセリフを**声で言う** | `@say` / `@cue say=` を発表前に合成 (Windows 標準音声・WinRT・Style-Bert-VITS2・pyopenjtalk) | 1 文 1.1 秒。口パクつき |
| 発表者の声を**聞き取る** | whisper.cpp (`ggml-small`。日本語は base では誤りが多い) | 3.5 秒の音声を 5 秒で、正確に |
| 話しかけに**答える** (chat) | Ollama (`qwen2.5:7b` など) + スライドの内容 | 3〜6 秒で吹き込み + 声 |

「相棒 (chat)」タブで［相棒を始める］を押し、欄に書いて Enter。「難しい」「よくわからない」と言えば励まし、「よくわかった」と言えば「さすが！」とほめ、テストに出る問題を聞けば一緒に悩みます（これらは LLM を使わずすぐ返します）。発表窓が開いていれば、返事はキャラクターの吹き出しと声で出ます。［🎙 マイクを聞き始める］にすると、発表者がキャラクターの名前で呼んだときや「〜ですか？」と質問したときに答えます (ほかは相づちだけ)。

Linux / macOS で日本語の声を出すには、次のどちらかを入れてください (Windows は標準音声があるので不要。Windows でも Open JTalk の声にするなら pyopenjtalk-plus。MANUAL.md §3.3)。

```bash
# pyopenjtalk (おすすめ。辞書と声を同梱)
uv venv ~/.local/share/asl/python-tts --python 3.11
uv pip install --python ~/.local/share/asl/python-tts/bin/python pyopenjtalk numpy soundfile
# 音声認識 (whisper.cpp)
git clone --depth 1 https://github.com/ggml-org/whisper.cpp ~/.local/src/whisper.cpp
cd ~/.local/src/whisper.cpp && cmake -B build -DCMAKE_BUILD_TYPE=Release && cmake --build build -j
sh ./models/download-ggml-model.sh small && sh ./models/download-vad-model.sh silero-v5.1.2
# 返事を作る LLM
ollama pull qwen2.5:7b
```

## 配る人が共有フォルダを用意しているとき

研究室などでアプリを配る人は、`tools/buildToolbox`（ツールボックス `.mltbx`）・`tools/publishToMatlabDrive`（フォルダの形）・`tools/buildApp`（単独アプリとインストーラー。MATLAB Compiler）で配るものを作り、自分の MATLAB Drive の共有フォルダなどに置けます。公開の共有フォルダはありません。この文書では、置き場所を仮に `slidetools`（ツールボックスと単独アプリ）・`animatedslide`（フォルダの形）と書きます。

フォルダの形 `animatedslide` には、アプリの動作に要るものだけが入っています。共通の部品 SlideCore も中（`SlideCore/`）に入っているので、このフォルダだけで動きます。自分の MATLAB Drive か PC に写してから、MATLAB でそのフォルダに移動して `AnimatedSlideApp` です。一番上にチュートリアルの PDF と動画（`AnimatedSlide入門.pdf` / `.mp4`）、マニュアルの PDF、チュートリアルのコンテンツファイル（`AnimatedSlide入門.aslpres`。`AnimatedSlideApp("AnimatedSlide入門.aslpres")` で開けます）、`pwa/` があります。受け取ったツールボックスと単独アプリのインストーラーの入れ方は [MANUAL.md](MANUAL.md) の「3.1 入れ方」。

## 必要なもの

- MATLAB R2023b 以降（R2026b で確認）。Audio / Signal Processing / Image Processing / Text Analytics Toolbox（VoicedSlide と同じ）
- SlideCore 0.19.0 以上（共通の部品。別のリポジトリ https://github.com/msiplab/SlideCore。AnimatedSlide の**隣のフォルダ** `../SlideCore` に clone するか、環境変数 `SLIDECORE_ROOT` で場所を指定。ツールボックス・フォルダの形・単独アプリには同梱）
- Poppler（`pdftoppm`）か Photoshop（PDF の画像化）
- 任意: Ollama（相棒の返事・絵コンテの自動生成）、whisper.cpp（発表者の声を聞く）、pyopenjtalk か OS の音声合成（キャラクターの声）、ffmpeg（記録動画）

## 構成

| 場所 | 役割 |
|---|---|
| `AnimatedSlideApp.m` | アプリ本体 (uifigure) |
| `+asl/` | 処理本体 (台本の @ 行、段階、書き出し、発表窓、キャラクター、絵コンテ、エージェント) |
| `web/` | ビューワーのページ (uihtml で表示。外部ライブラリなし) |
| `characters/` | 既成のキャラクター |
| `aslSetup.m` | パスの設定 (共通の部品 SlideCore を探す。アプリが自動で呼ぶ) |
| `plugins/` | 組み込みのプラグイン (scene = 背景・前景、cast = キャラクター、chart = グラフ、live = MATLAB の描画、quiz = クイズ・分岐、course = 学習の記録・修了証)。各 `plugin.json` + MATLAB のクラス + `page.js` |
| `docs/PLUGINS.md` | プラグインの作り方 (開発者向け。フォルダの形で配ったものでは一番上の `PLUGINS.md`) |
| `tools/` | 開発用の道具 (`publishToMatlabDrive`・`buildToolbox` (.mltbx)・`buildApp` (アプリ全体の単独アプリとインストーラー)・`buildPwa`・`buildViewerApp`・`makeMsipCharacter`) と、実行時に使う `anime_portrait.py` (似顔絵の生成) |
| SlideCore (別のリポジトリ https://github.com/msiplab/SlideCore) | VoicedSlide と共通の部品 (`+slc`: 台本・TeX・PDF と指し棒の位置・声の合成・聞き取り・設定)。隣のフォルダ `../SlideCore`。ツールボックス・フォルダの形・単独アプリには同梱。アドオンの作り方は SlideCore の `ADDONS.md` |
| `CREDITS.md`・`CHANGELOG.md`・`LICENSE` | 素材と外部ツールの出所と表示義務・変更履歴・MIT |
| `templates/` | ひな形: PDF に添える台本 (`template_script.md`) と TeX (beamer) のひな形 (`animatedslide-template.tex`)。英語版は `*_en.md` / `*-en.tex` |
| `samples/demo/` | 見本 (`makeDemo` で PDF と台本を作って開く) |
| `samples/plugins/example-theme/` | 宣言だけのプラグインの見本 (`@theme`。「プラグイン」のタブで取り込む) |
| `samples/plugins/live-poll/` | MATLAB のコードのプラグインの見本 (`@livepoll`。クイズの答えを発表中に数えて棒グラフに。初めて使うときに確認) |
| `resources/` | MSIP Lab のロゴ (窓のアイコン・ヘッダー・発表画面の隅) |
| `latex/aslnarration.sty` | TeX にセリフと演出を書くための命令 |
| `docs/tutorial/` | beamer のチュートリアル (そのまま上演できる) |
| `MANUAL.md`・`docs/manual/` | ユーザーマニュアル (Markdown と、同じ内容の PDF) |
| `docs/pwa/` | ブラウザだけで `.aslpres` を開くビューワー (PWA。`tools/buildPwa` が作る) |
| `aslViewer.m` | 専用ビューワーの入口 (`tools/buildViewerApp` で MATLAB Compiler の単独アプリに) |
| `tests/tAsl.m` | 単体テスト (`runtests("tests")`) |
| `LICENSE` | ライセンス (MIT) |

素材と外部ツールの出所・**公開するときの表示義務**は [CREDITS.md](CREDITS.md) をご覧ください。

使い方の詳しい説明は [MANUAL.md](MANUAL.md)（PDF 版は `docs/manual/` で `latexmk` を実行して作ります）。プラグインの作り方は [docs/PLUGINS.md](docs/PLUGINS.md)。

## 開発について

開発には MATLAB Agentic Toolkit と Claude Code を利用しました。

## 公式の配布元

- 公式の配布元は、このリポジトリ（<https://github.com/msiplab/AnimatedSlide>）と、その [Releases](https://github.com/msiplab/AnimatedSlide/releases) だけです。ほかの場所で配られているものの中身は、作者は保証しません。
- Releases のツールボックス（`.mltbx`）には、SHA-256 の値をリリースの説明に載せています。受け取ったファイルは、次のコマンドの結果と比べて確かめられます。
  - Windows: `certutil -hashfile AnimatedSlide-<版>.mltbx SHA256`
  - Linux: `sha256sum AnimatedSlide-<版>.mltbx`　macOS: `shasum -a 256 AnimatedSlide-<版>.mltbx`
- リリースのタグには、作者の署名を付けています（`git tag -v v<版>`）。
- ライセンスが許すのは、ソフトウェアの利用・改変・再配布です。作者や研究室（MSIP Lab, Niigata University）の名前を、改変したものの宣伝や保証に使う許可は含みません。改変して配るときは、改変したものであることが分かるようにしてください。
- 作者や研究室を名乗る偽の配布物や、書き換えられた配布物を見つけたら、[Issues](https://github.com/msiplab/AnimatedSlide/issues) で知らせてください。

## 著作権とライセンス

Copyright (c) 2026 Shogo Muramatsu (MSIP Lab, Niigata University)

コードは MIT License（[LICENSE](LICENSE)。共通の部品 SlideCore も MIT）です。ただし **MSIP Lab のロゴ（`resources/logomsiplab.png`）とキャラクター「ミッピー」の意匠（`characters/msip/`）は研究室のもので、MIT の対象外**です。研究室以外での転用はできません。同梱物と外部ツールの出所・表示義務は [CREDITS.md](CREDITS.md) をご覧ください。
