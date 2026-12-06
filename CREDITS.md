# 素材と外部ツールの出所（クレジット）

AnimatedSlide に**同梱しているもの**と、**同梱せずに呼び出すだけのもの**を分けて書きます。
守るべき表示義務は「[公開するときに表示が必要なもの](#公開するときに表示が必要なもの)」にまとめました。

最終確認: 2026-10-16（リポジトリの全ファイルを棚卸し）

## このリポジトリに入っているもの

| もの | 出所 | 扱い |
|---|---|---|
| `+asl/`・`AnimatedSlideApp.m`・`aslSetup.m`・`tests/` | このプロジェクトで書いた**自作** | — |
| `web/`（HTML・CSS・JavaScript） | **自作**。外部ライブラリ・CDN・他人のコードの断片を**含まない**（ビューワーは素の JavaScript、グラフも自前の SVG 描画） | — |
| `latex/aslnarration.sty` | **自作**。SlideCore の `latex/s2vnarration.sty`（同じ作者）を読み込んで拡張する | — |
| `docs/tutorial/`・`samples/` | **自作**（文章・デモのスライドとも。引用した他人の文章はない） | — |
| `docs/tutorial/tutorial-demo-ceb6_public.json` | チュートリアルの修了証のデモ用の公開鍵（`asl.certKeys` で作った。秘密鍵は捨てた） | — |
| `samples/plugins/example-theme/bg-gradient.png` | **自作**（MATLAB で計算したグラデーション。宣言だけのプラグインの見本） | MIT |
| `tools/`（`makeMsipCharacter.m`・`anime_portrait.py` ほか） | **自作** | — |
| `characters/msip/`（キャラクター「ミッピー」の部品 PNG と character.json） | `tools/makeMsipCharacter.m` が**図形から生成**したもの（手描きの絵・他人の素材は使っていない）。意匠は下の MSIP Lab のロゴをもとにした派生 | 研究室のもの |
| `resources/logomsiplab.png` | **MSIP Lab（新潟大学 村松研究室）のロゴ**。VoicedSlide（同じ作者）から複製 | 研究室以外での転用は不可 |

**同梱していないもの**: 書体のファイル（.ttf/.otf/.woff）は 1 つも入っていません。CSS や MATLAB のコードで
`Yu Gothic UI`・`Meiryo`・`Noto Sans CJK JP`・`Hiragino Sans`・`Consolas` を**名前で指定するだけ**で、
利用者の PC に入っているものを使います。

## 土台

- **SlideCore**（別のリポジトリ https://github.com/msiplab/SlideCore。同じ作者、MIT）: VoicedSlide と共通の部品（台本・tex・PDF と指し棒の位置・声の合成・聞き取り・設定）。
  git で取り出すときは隣のフォルダ `../SlideCore` に置き、フォルダの形（MATLAB Drive の写し）・ツールボックス（`.mltbx`）・単独アプリには `SlideCore/` として同梱する（`tools/publishToMatlabDrive`・`buildToolbox`・`buildApp`）。
- **VoicedSlide**（別のリポジトリ https://github.com/msiplab/VoicedSlide。同じ作者）: 姉妹のアプリ。0.7.0 から AnimatedSlide は使わない
  （［🎞 VoicedSlide 用に書き出す］で渡す資料を作るだけ）。

## 外部ツール（同梱せず、利用者が入れて呼び出すだけ）

| ツール | ライセンス | 使うところ |
|---|---|---|
| [whisper.cpp](https://github.com/ggml-org/whisper.cpp) | MIT（`Copyright (c) 2023-2026 The ggml authors`） | 発表者の声の文字起こし（`asl.transcribeWav`） |
| Whisper のモデル（`ggml-*.bin`）・Silero VAD のモデル | 各モデルの規約 | 同上 |
| [Ollama](https://ollama.com) とモデル（Qwen など） | Ollama は MIT。**モデルは個別の規約**（Qwen は独自のライセンス。使う前に確認してください） | 相棒の返事・絵コンテ（`asl.Companion`） |
| [pyopenjtalk](https://github.com/r9y9/pyopenjtalk) 0.4.1 | MIT。**内部に下記を含む** | 日本語の音声合成（SlideCore の `tools/openjtalk_tts.py`） |
| └ Open JTalk / hts\_engine API | Modified BSD | 同上 |
| └ 辞書 `open_jtalk_dic_utf_8-1.11` | BSD-3-Clause（奈良先端科学技術大学院大学・UniDic コンソーシアム） | 同上 |
| └ **HTS Voice「Mei」** | **CC BY 3.0**（下記） | 同上 |
| └ marine | Apache-2.0 | 同上 |
| **HTS Voice「NIT ATR503 M001」**（男性の声。[Open JTalk](https://open-jtalk.sourceforge.net/) の配布物 `hts_voice_nitech_jp_atr503_m001-1.05`） | **CC BY 3.0**（名古屋工業大学・東京工業大学。下記）。**同梱しません**（利用者が `~/.local/share/slc/htsvoice/` に入れる） | 日本語の音声合成の男性の声（設定の［Open JTalk の声］= M001） |
| [pyopenjtalk-plus](https://github.com/tsukumijima/pyopenjtalk-plus) 0.4.1.post9（**Windows**。pyopenjtalk は Windows でビルドできないため） | MIT。**内部に Open JTalk・辞書（BSD-3-Clause）・HTS Voice「Mei」（CC BY 3.0）を含む**（上と同じ） | 同上 |
| └ SudachiPy / SudachiDict-core | Apache-2.0（ワークスアプリケーションズ） | 同上（pyopenjtalk-plus の読みの補正） |
| └ ONNX Runtime（`pyopenjtalk-plus[onnxruntime]` で入る） | MIT（Microsoft） | 同上（「何」の読み分けのモデルを動かす） |
| [soundfile](https://github.com/bastibe/python-soundfile) | BSD-3-Clause（内部の libsndfile は LGPL と BSD の混在。利用者の PC にあるだけで、このリポジトリは再配布しません） | 同上 |
| [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M)（モデル v1.0）と [kokoro-onnx](https://github.com/thewh1teagle/kokoro-onnx) 0.6 | モデルは Apache-2.0（hexgrad）、kokoro-onnx は MIT。**同梱しません**（利用者が `~/.local/share/slc/kokoro` に入れる）。発音の下ごしらえに espeak-ng（GPL-3.0。espeakng-loader が持つ）と phonemizer（GPL-3.0）、推論に ONNX Runtime（MIT）を使う。いずれも外部のプロセスとして呼ぶだけ | 英語の音声合成（SlideCore の `tools/kokoro_tts.py`。表示義務はありません） |
| [Qwen-Image-Edit-2511](https://huggingface.co/Qwen/Qwen-Image-Edit-2511)（画像を編集する拡散モデル） | Apache-2.0（Qwen チーム、Alibaba Cloud）。**同梱しません**（利用者が `~/.local/share/asl/python-portrait`・`%LOCALAPPDATA%\asl\python-portrait` の Python に入れ、PC の中で動かす） | 写真からアニメ風の似顔絵（`tools/anime_portrait.py`・`asl.makeAnimePortrait`）。作った似顔絵は発表画面・録画・始める前の案内に「似顔絵: 写真から生成 AI (Qwen-Image-Edit-2511) で作成」と出す |
| └ [diffusers](https://github.com/huggingface/diffusers) / [PyTorch](https://pytorch.org) | Apache-2.0（Hugging Face）/ BSD-3-Clause（PyTorch の作者たち） | 同上（モデルを動かす） |
| └ [bitsandbytes](https://github.com/bitsandbytes-foundation/bitsandbytes) | MIT | 同上（GPU のメモリが 46 GB 未満のとき、モデルを 8 ビットで読む） |
| └ [rembg](https://github.com/danielgatis/rembg) と isnet-anime の重み（[skytnt/anime-seg](https://github.com/SkyTNT/anime-segmentation)） | MIT / Apache-2.0 | 同上（人の形を切り出す） |
| [Style-Bert-VITS2](https://github.com/litagin02/Style-Bert-VITS2) | AGPL-3.0（**外部コマンドとして呼ぶだけ**。コードは取り込んでいません） | 講師の声に似せた音声合成（VoicedSlide 経由） |
| [GPT-SoVITS](https://github.com/RVC-Boss/GPT-SoVITS) | MIT | 同上 |
| ffmpeg / Poppler（`pdftoppm`・`pdfdetach`）/ TeX Live（LuaLaTeX・beamer） | 各プロジェクトのライセンス | 記録・PDF の画像化と添付の読み出し・チュートリアルの組版 |
| MATLAB Runtime（MathWorks。無料） | MathWorks の MATLAB Runtime のライセンス（**同梱しない**。単独アプリのインストーラーが MathWorks のサイトから入れる） | MATLAB を持たない人向けの単独アプリ（`tools/buildApp`・`buildViewerApp`） |

## 公開するときに表示が必要なもの

### HTS Voice「Mei」（CC BY 3.0）

`pyopenjtalk` で作った音声は、同梱されている HTS Voice「Mei」が元になっています。
この声を含む**発表の録音・動画・音声ファイルを公開するときは、表示が必要**です。

> HTS Voice "Mei"
> released by MMDAgent Project Team — http://www.mmdagent.jp/
> Copyright (c) 2009-2013 Nagoya Institute of Technology, Department of Computer Science
> This work is licensed under the Creative Commons Attribution 3.0 license.

AnimatedSlide は、声を合成して書き出した発表の画面（左下）と始める前の案内に、使った音声合成を自動で表示します（`asl.ttsCredit`。Mei のときはこの表示を含む）。動画の説明欄などには、次のように書いてください。

表示の例（動画の説明欄やスライドの隅に）:

> 音声合成: HTS Voice「Mei」(MMDAgent Project Team / 名古屋工業大学, CC BY 3.0) を pyopenjtalk 経由で使用

アプリは、この経路で音声を作ったときにログで知らせます。
### HTS Voice「NIT ATR503 M001」（CC BY 3.0。男性の声）

設定の［Open JTalk の声］を M001 にして作った音声は、この声が元です。公開するときは表示が必要です（配布物の `COPYING` の本文）。

> HTS Voice "NIT ATR503 M001" released by HTS Working Group — http://open-jtalk.sourceforge.net/
> Copyright (c) 2003-2012 Nagoya Institute of Technology, Department of Computer Science / 2003-2008 Tokyo Institute of Technology, Interdisciplinary Graduate School of Science and Engineering
> This work is licensed under the Creative Commons Attribution 3.0 license.

表示の例: 「音声合成: Open JTalk (pyopenjtalk) / HTS Voice「NIT ATR503 M001」© 名古屋工業大学 (CC BY 3.0)」（`slc.ojtCredit`。発表画面と VoicedSlide の動画の「合成音声」の印に自動で出ます）

Windows の標準音声など**ほかのエンジンを使ったときは、この表示は要りません**
（ただし各エンジンの利用規約を確認してください）。

## 商標

MATLAB・Simulink・Photoshop・Premiere Pro・Windows・PowerPoint などの名前は、それぞれの持ち主の商標です。
説明のために名前を出しているだけで、提携や推薦を意味しません。

## 外に出さない情報

発表者の音声・文字起こし・学習用の声は、**この PC の中だけ**で扱います。
文字起こしは whisper.cpp、相棒の返事は Ollama（`localhost` のみ）、音声合成は PC の中のエンジンを使い、
ネットワークには送りません。詳しくは [MANUAL.md](MANUAL.md) の「声・聞き取り・相棒（chat）」を参照してください。

## 開発に使ったツール

開発には MATLAB Agentic Toolkit と Claude Code を利用しました（コードと文書の作成・確認。アプリには含まれず、実行にも要りません）。

## このリポジトリのコードのライセンス

MIT License（`LICENSE`）。Copyright (c) 2026 Shogo Muramatsu (MSIP Lab, Niigata University)。共通の部品 SlideCore と VoicedSlide も MIT。

ただし、MSIP Lab のロゴ（`resources/logomsiplab.png`）とキャラクター「ミッピー」の意匠（`characters/msip/` の部品と `tools/makeMsipCharacter.m` が作る形）は研究室のもので、MIT の対象外です（研究室以外での転用はできません）。
