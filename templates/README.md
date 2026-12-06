# ひな形（AnimatedSlide） / Templates

自分の発表を作るときの出発点です。どちらか一方を写して使います。日本語版と英語版（`_en` / `-en`）があります。

| ファイル | 使いかた |
|---|---|
| `template_script.md`（英語版 `template_script_en.md`） | **PDF に添える台本**。スライドの PDF（PowerPoint・Keynote・Google スライドなど何で作ってもよい）と同じフォルダに `<PDF の名前>_script.md` という名前で写し、セリフと `@` 行を書きます。アプリで PDF を選ぶと読み込みます。TeX は要りません |
| `animatedslide-template.tex`（英語版 `animatedslide-template-en.tex`） | **TeX（beamer）で書く**ときのひな形。スライド・セリフ（`\narration`）・キャラクターの指示（`\aslchar` など）を 1 つのファイルに書きます。アプリの［選ぶ…］でこの tex を開くと組版して読み込みます（写した先でもそのまま組版できます） |
| `latexmkrc` | このフォルダのままコマンドで組版するときの設定（`latexmk animatedslide-template.tex`）。アプリで開くときは要りません |

英語版を使うときは、アプリの設定タブで［音声の言語］を English に、字幕を出すなら［字幕の言語］も English にします（指し棒の語探しと読み上げが英語のセリフを使います）。

書き方の詳しい説明は [MANUAL.md](../MANUAL.md) の「台本の書き方」と「TeX（beamer）にセリフと演出を書く」。見本は `samples/demo/`（`makeDemo` で PDF を作って上演）と、チュートリアル `docs/tutorial/animatedslide-tutorial.tex`。

## English

Starting points for your own presentation. Copy one of them.

| File | Use |
|---|---|
| `template_script_en.md` | **Script for a PDF.** Copy it next to your slide PDF (made with PowerPoint, Keynote, Google Slides, …) as `<PDF name>_script.md` and write the narration and `@` lines. The app reads it when you choose the PDF. No TeX needed |
| `animatedslide-template-en.tex` | **Beamer (TeX)**: slides, narration (`\narration[en]`) and character directions (`\aslchar` etc.) in one file. Open it with [Choose…] in the app; the app typesets and reads it |
| `latexmkrc` | Settings for typesetting in this folder from the command line (`latexmk animatedslide-template-en.tex`) |

In the app's Settings tab set **Audio language = English** (and **Subtitle language = English** for subtitles), so that pointer search and narration use the English lines.
