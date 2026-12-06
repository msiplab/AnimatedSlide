# プラグインの作り方（開発者向け）

AnimatedSlide の演出は「プラグイン」で広げます。利用者向けの使い方は [MANUAL.md](../MANUAL.md) の「プラグイン」の章にあります。この文書は、プラグインを**作る**人のためのものです。

## 3 つの種類

| 種類 | 置き場所 | 中身 | 動く場所 |
|---|---|---|---|
| **組み込み**（code） | リポジトリの `plugins/<id>/` | `plugin.json` + MATLAB のクラス（任意）+ ページの JS / CSS | MATLAB・ブラウザ版・PWA のすべて |
| **宣言だけ**（preset） | 利用者のフォルダ `asl.userPluginsDir()` | `plugin.json` + 画像 | すべて（組み込みの `@` 行に展開されるので、ページには何も要らない） |
| **MATLAB のコード**（matlab） | 利用者のフォルダ | `plugin.json` + `asl.LivePlugin` を継いだクラス | 描画の結果はすべてで出る。発表中の応答は MATLAB で動かすときだけ。初めて使うときにアプリが確認する |

ページの JS を持てるのは組み込みだけです（PWA で他人の資料のコードを走らせないため）。MATLAB のコードのプラグインは、MATLAB で AnimatedSlide を動かすとき（ツールボックス・フォルダの形）だけ動きます。MATLAB を持たない人向けの単独アプリ（MATLAB Compiler）は、後から足した MATLAB のコードを実行できないので、一覧に「単独アプリでは使えません」と出して使いません（宣言だけのものは単独アプリでも使えます）。利用者の `plugin.json` に `page` や（preset の）`matlab` を書いても無視して知らせます。

## plugin.json

```json
{
  "id": "chart",                       // フォルダの名前と同じ。timeline の slides[k].fx.<id> のキーにもなる
  "name": "グラフ",                    // 設定タブの見出し・一覧に出る名前 (i18n_en.csv で英訳)
  "version": "1.0.0",
  "description": "…",
  "type": "code",                      // code (組み込み) / preset / matlab。組み込みは省略可
  "directives": ["chart"],             // 受け持つ @ 行の語 (@chart)。無ければ []
  "layer": "foreground",               // 目安: background / foreground / character / overlay
  "order": 50,                         // 読み込みと呼ぶ順 (小さい順)。scene 5 → cast 10 → chart 50 → live 55 → quiz 60 → course 65
  "matlab": "aslChartPlugin",          // asl.Plugin を継いだクラス (無ければ asl.Plugin = 引数をそのまま渡す)
  "page": { "js": ["page.js"], "css": ["page.css"] },
  "settings": [                        // 設定タブに自動で出る (組み込みだけ)。既定値は asl.defaultConfig に入る
    { "name": "chartPalette", "label": "グラフの配色", "kind": "dropdown2",
      "items": ["MSIP (青・橙・緑)", "あざやか", "グレー"], "values": ["asl", "vivid", "gray"], "default": "asl", "tip": "" }
  ]
}
```

`settings` の `kind` は設定タブと同じ `dropdown` / `dropdown2` / `number`（`limits`）/ `text` / `check` / `file`（`filter`）。値は `asl.exportViewer` が timeline の `config.<name>` にそのまま渡します。`name` が `…File` で終わると project.json に相対パスで入ります。

## 流れ

```
台本の @ 行 ─asl.readDirectives→ T (語が本体かプラグインの directives にあるものだけ)
  ─asl.buildSteps→ steps(k).fx.<id> = {kind, items}   … プラグインの build(kind, pos, args, k) の結果の並び
                                                       (preset はここで expand してから同じ流れ)
  ─asl.exportViewer→ プラグインの export(items, k, cfg, ctx) → slides[k].fx.<id> (データ・素材) と段階の数
                     layout(cb, k, items, cfg) → slides[k].cb (スライドを描く場所)
                     exportConfig(cfg, ctx)    → config.<…> (資料全体の値)
                     config.plugins = 使ったプラグインの id
ページ ─viewer.js→ ASL.plugins.register(id, factory) で登録した順に onTimeline / onSlide / onStep …
```

## MATLAB 側（`asl.Plugin`）

| メソッド | いつ | 返すもの |
|---|---|---|
| `build(kind, pos, args, k)` | 台本を読んだとき、@ 行 1 つごと | その項目（構造体。既定は `args` + `pos`） |
| `export(items, k, cfg, ctx)` | 書き出しのとき、スライドごと | `[items, nSteps, msgs]`。`ctx` = `viewerDir`・`mediaDir`（`<viewer>/media/<id>`）・`srcDirs`（素材を探す順: 台本 → PDF → tex → 出力先 → pwd）・`nSlides`・`nSteps`（本体で決まった段階の数） |
| `exportConfig(cfg, ctx)` | 書き出しのとき、資料で 1 回 | `[conf, msgs]`。`conf` の項目を `config` に足す |
| `layout(cb, k, items, cfg)` | 書き出しのとき、スライドごと | スライドを描く場所 `[x y w h]`（舞台の画素）。ポインタ・キャラクター・グラフも合わせて動く |

- 素材のファイルは `ctx.mediaDir` にコピーし、項目には `media/<id>/…` の相対パスを入れます（この PC のパスを timeline に書かない。`plugins/scene/aslScenePlugin.m` の `media` が手本）。
- 項目の並びはセル（`jsonencode` が 1 つでも配列にする）。`asl.exportViewer` の `fxOut` がそのまま配列にします。
- 警告は `msgs` に文で返します（アプリのログに出ます）。エラーで止めないでください。
- `asl.pluginFor(kind)` が factory です。同じプラグインは 1 つだけ作って使い回します。プラグインを直したら `asl.plugins(Refresh=true)` と `asl.pluginFor()` で読み直します。
- 共通の小さな関数: `asl.getf(s, name, default)`（フィールドが無ければ既定値）。

## ページ側（`ASL.plugins.register`）

```js
(function () {
  const ASL = window.ASL;
  ASL.plugins.register("myfx", (ctx) => ({           // ctx = {id, send(name, data)} → MATLAB に plugin {id, name, data}
    onTimeline: (tl) => { /* 資料を読んだとき。tl.config に設定の値 */ },
    onSlide: (sl, items) => { /* スライドに入ったとき。items = sl.fx.myfx */ },
    onStep: (sl, step, items) => { /* 段階が変わったとき */ },
    onKey: (e) => false,                             // キー。受け持ったら true (asl-input.js より先に聞く)
    onHold: ({ sl, step, leaving }) => false,        // 「次へ」の前に、どのプラグインの onBeforeNext よりも先に聞く。真なら止める (行き先は決めない)
    onBeforeNext: ({ sl, step, leaving }) => null,   // 「次へ」の前。"block" (止める) / {slide, step} (行き先) / {stay: true}。最初に値を返したプラグインで決まる
    onBeforeLeave: async (sl) => null,               // 代理モードで読み終えて次へ行く前 (Promise で待てる)。{slide, step} / {stay: true}
    onGate: (from, to) => null,                      // 別のスライドへ移る前 (飛ぶときも)。番号を返すとそこへ (課題を解かずに先へ飛ばない。quiz・course)
    onMessage: (name, data) => {},                   // MATLAB からの知らせ (sendEventToHTMLSource(h, "plugin", struct(id=, name=, data=)))
    probe: () => ({ /* ping への返事に載せる状態 (確認・テスト用) */ })
  }));
})();
```

- 呼ぶ順はプラグインの `order` → ナレーション（`asl-narr.js`）。`ASL.onSlide` を包まないでください（0.8.1 までのやり方。テスト `pluginRegistry` が見ます）。
- 舞台の座標: `ASL.toStage(x, y)` がスライドの割合（0〜1）を舞台の画素に直します。`ASL.state.tl` が timeline、`ASL.state.slide` / `step` が今の位置。
- 素材のパスは必ず `ASL.res(path)` を通します（1 ファイルの HTML と PWA では data: / blob: に置き換わる）。
- 自分の DOM は `#stage` の中に作ります。重なりは `#sceneBg` → `#slide` → `#sceneFg` → `#charts` → `#live` → `#chars` → `#bubbles` → `#quiz` → `#course` の順。クリックでスライドを送らせたくない部品は `mousedown` を `stopPropagation`。
- 文は `ASL.state.lang`（ja / en）で切り替えます（`plugins/quiz/page.js` の `TXT` が手本）。
- `page.js` のほかに部品の JS を並べられます（`"js": ["cert.js", "page.js"]`。登録はどれか 1 つで）。ページの動きのテストは `tests/js/`（node。`miniviewer.js` が `ASL.plugins` と next / goto を同じ形で持つ）。
- MATLAB から送られる `string` は 1 要素の配列で届きます。`char` で送るか、ページ側で開いてください。
- ページを直しても、発表窓は `asl.exportViewer` で書き出し直すまで古いままです（`?v=` のキャッシュ）。

## 宣言だけのプラグイン（`asl.PresetPlugin`）

`presets` に、`@` を取った行のひな形を並べます。`{名前}` に引数が入り、`image=` / `video=` / `data=` はプラグインのフォルダから探します。3 段まで入れ子にできます。見本: `samples/plugins/example-theme/`。

## MATLAB のコードのプラグイン（`asl.LivePlugin`）

```matlab
classdef myPlugin < asl.LivePlugin
    methods
        function img = render(obj, item, k, cfg)      % 書き出すときの絵 (figure / PNG のパス / 配列)。[] なら無し
        end
        function onEvent(obj, ev, api)                % 発表中。ev.name = start / slide / step / answer / click / end
            % ev.slide, ev.step, ev.data, ev.items (このスライドのこのプラグインの @ 行)
            % api.show(key, 図, At=[x y w h]) / api.clear(key) / api.say(text) / api.act(actions) / api.goto(slide, step)
        end
    end
end
```

- 許可は `asl.pluginApproval(id)`（この PC の設定。コードの内容の印と一緒）。アプリが初めて使う前に確認します。
- 発表窓の `asl.LiveHub` が出来事を配ります。エラーは警告になり、発表は止まりません。
- 見本: `samples/plugins/live-poll/`。ひな形を作るには `asl.newPlugin("myfx", Type="matlab")`。

## 安全の決まり

- コードを含むプラグインのうち、ページの JS を持てるのは組み込みだけ。利用者の MATLAB のコードは、初めて使うとき（コードが変わったときも）アプリが確認し、許可したものだけをパスに乗せて動かす（`asl.pluginFor` が許可を確かめてから `addpath`。`asl.pluginApproval` の印はフォルダの中の全ファイルから）。MATLAB・AnimatedSlide・SlideCore の関数と同じ名前のファイルを持つプラグインは使わない（乗っ取り防止）。
- 配った資料（`.aslpres` など）の中のコードは実行しない。`@chart fn=` の MATLAB の関数は、その PC のパスにあるものだけ（資料と一緒に配られた関数は自動では読まない）。

## 試し方

- 単体テスト: `tests/tPlugins.m`（プラグインの仕組みと組み込みのプラグイン）。`runtests("tests")`。
- 組み込みのプラグインのクラス（`plugins/<id>/*.m`）は名前で作るので、単独アプリ（`tools/buildApp`）では `plugins/` をフォルダごと AdditionalFiles に入れている。データのファイルは `p.dir`（`asl.plugins` が `asl.appRoot()` から引く）からたどり、`mfilename` から組み立てない（単独アプリでは置き場所が違う）。
- 発表窓の状態は `ping` → `pong` で見られます: `P.send("ping", struct())` の返事 `OnEvent("pong", d)` の `d.plugins.<id>` に各プラグインの `probe()` の結果。
- 発表窓の画面写真（Linux）: `import -window "$(xwininfo -name '<窓の名前>' | awk '/Window id/{print $4}')" out.png`。
