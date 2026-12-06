# 見本のテーマ（宣言だけのプラグイン）

AnimatedSlide の「宣言だけのプラグイン」の見本です。画像と `plugin.json` だけでできていて、コードは持ちません。

- 取り込み方: アプリの設定タブの最後「プラグイン」で［取り込む…］を押し、このフォルダを選びます（利用者のプラグインのフォルダにコピーされます）
- 台本での使い方: `@theme title text="ようこそ"`・`@theme section`・`@theme qa`・`@theme calm`（tex なら `\asldirective{theme qa}`）
- `presets` の 1 行は、台本の `@` 行から `@` を取ったもの（`bg …`・`fg …`・`expr …` など）。`{text}` のような `{名前}` には、同じ名前の引数が入ります
- 画像（`bg-gradient.png`）は AnimatedSlide の作者が MATLAB で作ったもの（MIT）
