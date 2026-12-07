# AnimatedSlide

バージョン 1.0.0 (2026-12-06)

PDF のスライドと台本から、**アニメーションのキャラクター・吹き出し・声**を重ねて映す、MATLAB の**ライブ発表ビューワー**です。

- 動画は書き出さず、アプリそのものを発表に使います。
- 発表者が自分の声で話し、キーでスライドと「段階」を送ります。
- キャラクター「ミッピー」が、表情や相づちで反応します。

関連するリポジトリは次のとおりです。

| リポジトリ | 何をするか |
|---|---|
| [VoicedSlide](https://github.com/msiplab/VoicedSlide) | スライドとセリフから、ナレーション付きの動画を作る。台本の記法（`# slide N`・`[*語]`・`@en`）は共通 |
| [RefactoredSlide](https://github.com/msiplab/RefactoredSlide) | PDF や beamer の TeX を、PowerPoint で直せるスライドにする |
| [SlideCore](https://github.com/msiplab/SlideCore) | 3 つのアプリの共通の部品 |

AnimatedSlide は、VoicedSlide が無くても動きます。

## 説明の場所

| 読むもの | 場所 |
|---|---|
| ユーザーマニュアル | [MANUAL.md](MANUAL.md)（PDF 版は `docs/manual/` で `latexmk`） |
| プラグインの作り方 | [docs/PLUGINS.md](docs/PLUGINS.md) |
| 素材と外部ツールの出所・公開するときの表示義務 | [CREDITS.md](CREDITS.md) |
| 変更点 | [CHANGELOG.md](CHANGELOG.md) |

## 入れ方 (MATLAB を持っている人・持っていない人)

| 使う人 | 入れるもの | 起動 |
|---|---|---|
| **MATLAB を持っている** (かんたん) | [Releases](https://github.com/msiplab/AnimatedSlide/releases) のツールボックス `AnimatedSlide-<版>.mltbx` をダブルクリック (SlideCore も入る) | `AnimatedSlideApp` |
| **MATLAB を持っている** (開発者・最新の main) | AnimatedSlide と SlideCore を、同じ親フォルダに並べて取り出す (下のコマンド) | AnimatedSlide のフォルダで `AnimatedSlideApp` |
| **MATLAB を持っていない** | 単独アプリは公開していません。MATLAB Compiler を持つ人が `tools/buildApp` で作って渡せます ([MANUAL.md の 3.1](MANUAL.md#31-入れ方matlab-を持っている人持っていない人)) | スタート メニューの AnimatedSlide |
| **発表を見るだけ** | 何も入れない。受け取った 1 ファイルの HTML・`.aslpres` を開く | ダブルクリック |

ツールボックスの更新と削除は、MATLAB の［アドオン］→［アドオンの管理］で行います。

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

どの形でも、次の点は同じです。配る人が共有フォルダを用意しているときの入れ方も含めて、詳しくは [MANUAL.md の 3.1](MANUAL.md#31-入れ方matlab-を持っている人持っていない人) にあります。

- PDF を画像にする Poppler (`pdftoppm`) などの外部のツールは、その PC に入れます。
- 単独アプリでは、MATLAB のコードのプラグインと `@chart fn=` (MATLAB の関数で計算するグラフ) は使えません。

## 使い方

```matlab
AnimatedSlideApp                 % アプリを起動 (SlideCore を自動でパスに加える)
AnimatedSlideApp("lecture.pdf")  % PDF を開いた状態で起動
aslSetup                         % アプリを開かずに asl.* の関数を使うとき
```

画面を使わない流れは次のとおりです（見本は `samples/demo/makeDemo.m`）。

```matlab
[S, T] = asl.readScript("lecture_script.md", nSlides, outDir);   % セリフ table と @ 行
asl.exportViewer(cfg, S, T, fullfile(outDir, "viewer"));          % ページ・素材・timeline.json
P = asl.Presenter(fullfile(outDir, "viewer"), cfg);               % 発表窓 (uihtml)。→ / Space で送る
```
## できること

| 分野 | できること | マニュアル |
|---|---|---|
| キャラクター | 隣で表情・しぐさ・吹き出し・声で反応する。台本の `@char` `@expr` `@say` `@cue` で指示 | [9 章](MANUAL.md#9-キャラクター) |
| グラフ | CSV や MATLAB の関数のデータを、段階で順に出す `@chart` | [7 章](MANUAL.md#7-演出グラフ背景クイズ) |
| 背景・前景 | スライドの外側に色・画像・動画を置く `@bg` `@fg` | [7 章](MANUAL.md#7-演出グラフ背景クイズ) |
| クイズと分岐 | クリックで答える `@quiz` `@branch` | [7 章](MANUAL.md#7-演出グラフ背景クイズ) |
| 学習の記録と修了証 | 答えを PC の中に記録し、修了証のコードを出す `@course` `@summary` | [7 章](MANUAL.md#7-演出グラフ背景クイズ) |
| プラグイン | 宣言だけ (画像 + JSON) のものと、MATLAB のコードのもの | [8 章](MANUAL.md#8-プラグイン) |
| メインとサブ | 2 つの役に、姿と声を別々に割り当てる | [10 章](MANUAL.md#10-声聞き取り相棒chat) |
| 相棒 (chat) | 発表者の声を聞き、話しかけに答える。この PC の中だけで処理 | [10 章](MANUAL.md#10-声聞き取り相棒chat) |
| 配布 | ブラウザ・PWA・1 ファイルの HTML で配る。録画して MP4 にも | [13 章](MANUAL.md#13-配布するmatlab-の無い-pc-で見せる) |
| 署名 | 書き出したファイルに署名のファイル (.slcsig) を付ける | [13 章](MANUAL.md#署名を付けるなりすましへの備え) |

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

`@` 行の一覧は [MANUAL.md の 6 章](MANUAL.md#6-台本の書き方) にあります。

## キャラクター

既成の **ミッピー**（`msip`）が入っています。

- からだは、MSIP Lab のロゴのマーク（青・緑・橙の 3 枚）です。
- 顔は、**M（まゆ）・S（両目）・I（鼻）・P（口）** の字でできています。
- 右手に、先が人差し指の形の杖を持ちます。指さすときは、この杖でポインタの位置を指します。
- 性格は「いたずらっ子だけど憎めない」です。［登場する人］のタブの［性格］で、プロジェクトごとに書き換えられます。

キャラクターは自分でも作れます。作り方は [MANUAL.md の 9 章](MANUAL.md#9-キャラクター) にあります。

| 作り方 | ボタン（［登場する人］のタブ） | 要るもの |
|---|---|---|
| 部品ごとに描く | ［✏️ 新しく描く…］ | なし。最低限、からだとあたまがあれば動く |
| 手描きの絵を取り込む | お絵かきパッドの［画像を取り込む…］ | スキャンか撮影した画像 |
| 顔写真から線画の似顔絵 | ［📷 写真から似顔絵（線画）…］ | Computer Vision Toolbox |
| 顔写真からアニメ風の似顔絵 | ［🎨 写真から似顔絵（生成）…］ | NVIDIA の GPU と Python の環境（[3.5 節](MANUAL.md#35-アニメ風の似顔絵任意nvidia-の-gpu)） |

似顔絵は、本人の顔に限ります。写真はこの PC の中だけで処理し、外に送らず、保存もしません。生成した似顔絵が舞台にいる間は、発表画面と録画の隅に、生成 AI で作ったことを示す文が出ます。

描いたキャラクターの保存先は、同期されないフォルダです（Linux: `~/.local/share/asl/characters`、Windows: `%LOCALAPPDATA%\asl\characters`）。

## チュートリアル（beamer で書いた見本）

`docs/tutorial/animatedslide-tutorial.tex` は、AnimatedSlide の使い方を説明する beamer のスライドです。

- この資料そのものが、AnimatedSlide で上演できるデモです（ミッピーが説明します）。
- `makeTutorialVideo` で、ミッピーが全部読む動画（MP4）にもなります。

```matlab
addpath docs/tutorial
makeTutorial                 % 組版 → 書き出し → 発表窓
AnimatedSlideApp("docs/tutorial/animatedslide-tutorial.tex")   % アプリから開く
```

セリフとキャラクターの演出は、TeX の中に書きます。組版すると PDF に埋め込まれ、アプリが読み戻します。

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

書き方は [MANUAL.md の 12 章](MANUAL.md#12-texbeamerにセリフと演出を書く) にあります。

## 配布する (MATLAB の無い PC で見せる)

［📦 配布用に書き出し］（または `asl.exportPackage` / `asl.exportStandalone`）で、`<出力先>/dist/` に 3 つの形ができます。

| 形 | 開き方 | 向いている場面 |
|---|---|---|
| `名前.aslpres`（コンテンツファイル。zip） | 専用ビューワー / PWA / `AnimatedSlideApp("x.aslpres")` | 発表のファイルだけを渡す。中身は素材一式と `manifest.json` |
| `名前_web/`（フォルダ） | `index.html` をダブルクリック | USB メモリや共有フォルダで配る |
| `名前.html`（1 ファイル。画像と声を埋め込む） | ダブルクリック | メールや LMS で配る（チュートリアルで 9 MB） |

- どの形でも、スライド送り・段階・ポインタ・ミッピーの表情としぐさ・吹き出し・合成済みの声と口パクが動きます。
- 相棒 (chat) とマイクは、MATLAB が要るので入りません。

`.aslpres` を開く専用ビューワーは 2 つあります。

| ビューワー | 置き方・作り方 |
|---|---|
| PWA（ブラウザだけで動く） | `docs/pwa/` を Web サーバーに置く。ページに `.aslpres` を落とすか、`?open=<URL>` で開く。一度開けばオフラインでも動く |
| MATLAB Compiler の単独アプリ | 公開していません。MATLAB Compiler を持つ発表者が `tools/buildViewerApp` で作って配る。見る PC には同じ版の MATLAB Runtime が要る |

資料が何本もあるときの置き方（共通のスクリプトをまとめる `Shared=`、一覧のページを作る `asl.exportSite`）と、署名の付け方は、[MANUAL.md の 13 章](MANUAL.md#13-配布するmatlab-の無い-pc-で見せる) にあります。

## グラフ (@chart)

```markdown
@chart id=psnr kind=line data=sweep.csv x=sigma y=提案法,従来法 build=series from=2 at=0.46,0.20,0.52,0.64 xlabel=σ ylabel=PSNR title=復元の品質
@chart id=hist kind=bar fn=myHistogram build=points
```

| 引数 | 意味 |
|---|---|
| `data=` | CSV のファイル（1 行目が列名） |
| `fn=` | MATLAB の関数（table を返す） |
| `x=`・`y=` | 横軸の列と、コンマ区切りの系列 |
| `kind=` | `line`・`bar`・`scatter` |
| `build=` | `series`（系列を段階で順に出す。既定）・`points`（点を順に）・`none` |
| `at=x,y,w,h` | 置く場所（スライドの領域に対する比率） |
| `param=`・`values=` | パラメータを変えたグラフを作っておき、発表中に切り替える |

発表中は、点にマウスを重ねると値が出て、凡例を押すと系列の表示を切り替えられます。配布した HTML や PWA でも同じです。全部の引数は [MANUAL.md の 7 章](MANUAL.md#7-演出グラフ背景クイズ) にあります。

## メインとサブ (役と声)

［登場する人］のタブで、役ごとに**姿**と**声**を別々に選びます。

| 役 | 言うこと | 姿 | 声 |
|---|---|---|---|
| **メイン**（プレゼンター） | スライドのセリフ | 出さない / マスコット / 似顔絵（線画） / 似顔絵（生成） | 自分で話す（キーで送る） / 吹き込み（VoicedSlide の録音） / 音声合成（読み終えたら次へ） |
| **サブ**（アシスタント） | `@say`・質問・相棒の返事 | 同じ | 音声合成 / 出さない |

- 姿を出さなくても、声だけ割り当てられます。
- サブの［学生の代わりに質問する］で、メインが自分で話すときに、数枚ごとに質問します。
- 発表中は、**N** でメインの声、**M** でサブの声、**S** で字幕を切り替えます。
- 読み間違える語は、PDF の横の `<PDF 名>_dict.csv`（`from,to`）に読みを登録します。
- 画面の言語（日本語 / English）は、右上の［🌐］で選びます（VoicedSlide と共通の設定）。

くわしくは [MANUAL.md の 10 章](MANUAL.md#10-声聞き取り相棒chat) と [11 章](MANUAL.md#11-発表中の操作) にあります。

## 声と相棒 (音声合成・音声認識・chat)

キャラクターは**しゃべり**、**聞き**、**答え**ます。すべてこの PC の中だけで処理し、ネットワークには送りません。

| したいこと | 使うもの |
|---|---|
| キャラクターがセリフを**声で言う** | `@say` / `@cue say=` を発表前に合成（Windows 標準音声・WinRT・Style-Bert-VITS2・pyopenjtalk） |
| 発表者の声を**聞き取る** | whisper.cpp（`ggml-small`） |
| 話しかけに**答える** (chat) | Ollama（`qwen2.5:7b` など）とスライドの内容 |

- ［相棒 (chat)］のタブで［相棒を始める］を押し、欄に書いて Enter で話しかけます。
- ［🎙 マイクを聞き始める］にすると、キャラクターの名前で呼んだときや、質問したときに答えます。
- Windows は標準音声があるので、声のために入れるものはありません。Linux / macOS で日本語の声を出すには、pyopenjtalk などを入れます。

入れ方は [MANUAL.md の 3.3 節](MANUAL.md#33-キャラクターの声任意) と [3.4 節](MANUAL.md#34-聞き取りと相棒任意) にあります。

## 必要なもの

| もの | 何に使うか | 必要 |
|---|---|---|
| MATLAB R2023b 以降（R2026b で確認） | アプリ本体 | 必須 |
| Audio / Signal Processing / Image Processing / Text Analytics Toolbox | 声・画像・文の処理（VoicedSlide と同じ） | 必須 |
| [SlideCore](https://github.com/msiplab/SlideCore) 0.19.0 以上 | 共通の部品。ツールボックス・フォルダの形・単独アプリには同梱 | 必須 |
| Poppler（`pdftoppm`）か Photoshop | PDF の画像化 | どちらか必須 |
| pyopenjtalk か OS の音声合成 | キャラクターの声 | 任意 |
| whisper.cpp | 発表者の声を聞く | 任意 |
| Ollama | 相棒の返事・絵コンテの自動生成 | 任意 |
| ffmpeg | 録画 | 任意 |

GitHub から取ったときの SlideCore は、隣のフォルダ `../SlideCore` か、環境変数 `SLIDECORE_ROOT` の場所から探します。全部の一覧は [MANUAL.md の 2 章](MANUAL.md#2-必要なもの) にあります。

研究室などでアプリを配る人は、`tools/buildToolbox`（ツールボックス）・`tools/publishToMatlabDrive`（フォルダの形）・`tools/buildApp`（単独アプリ）で配るものを作れます。公開の共有フォルダはありません。受け取った人の入れ方は [MANUAL.md の 3.1](MANUAL.md#31-入れ方matlab-を持っている人持っていない人) にあります。

## 構成

| 場所 | 役割 |
|---|---|
| `AnimatedSlideApp.m` | アプリ本体 |
| `aslSetup.m` | パスの設定 (SlideCore を探す。アプリが自動で呼ぶ) |
| `aslViewer.m` | 専用ビューワーの入口 |
| `+asl/` | 処理の本体 (台本の @ 行、段階、書き出し、発表窓、キャラクター、絵コンテ) |
| `web/` | ビューワーのページ (外部ライブラリなし) |
| `characters/` | 既成のキャラクター |
| `plugins/` | 組み込みのプラグイン (背景・前景、キャラクター、グラフ、MATLAB の描画、クイズ・分岐、学習の記録・修了証) |
| `latex/aslnarration.sty` | TeX にセリフと演出を書くための命令 |
| `templates/` | 台本と TeX (beamer) のひな形 (日本語・英語) |
| `samples/demo/` | 見本 (`makeDemo` で PDF と台本を作って開く) |
| `samples/plugins/` | プラグインの見本 (宣言だけの `example-theme`、MATLAB のコードの `live-poll`) |
| `resources/` | MSIP Lab のロゴ |
| `tools/` | 配るものを作る道具 (`buildToolbox`・`buildApp`・`buildPwa`・`buildViewerApp`・`publishToMatlabDrive`) と、似顔絵の生成 (`anime_portrait.py`) |
| `docs/tutorial/` | beamer のチュートリアル (そのまま上演できる) |
| `docs/manual/` | ユーザーマニュアルの TeX (内容は MANUAL.md と同じ) |
| `docs/pwa/` | ブラウザだけで `.aslpres` を開くビューワー (PWA。`tools/buildPwa` が作る) |
| `tests/tAsl.m` | 単体テスト (`runtests("tests")`) |
| `CREDITS.md`・`CHANGELOG.md`・`LICENSE` | 出所と表示義務・変更履歴・ライセンス (MIT) |

共通の部品 [SlideCore](https://github.com/msiplab/SlideCore) は別のリポジトリです。アドオンの作り方は、SlideCore の `ADDONS.md` にあります。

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

- コードは MIT License です（[LICENSE](LICENSE)。共通の部品 SlideCore も MIT）。
- **MSIP Lab のロゴ（`resources/logomsiplab.png`）とキャラクター「ミッピー」の意匠（`characters/msip/`）は研究室のもので、MIT の対象外**です。研究室以外での転用はできません。
- 同梱物と外部ツールの出所・表示義務は [CREDITS.md](CREDITS.md) にあります。
