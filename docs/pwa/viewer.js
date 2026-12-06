/* AnimatedSlide viewer: slide + pointer + (later) characters / charts.
   Runs inside MATLAB's uihtml (Chromium). No external dependencies.
   MATLAB -> page : htmlComponent events "goto", "pointer", "act", "say", "mic", "chart", "reload", "black"
   page -> MATLAB : sendEventToMATLAB("ready"|"key"|"state"|"pointer"|"poke"|"sayEnd"|"error", data)        */
(function () {
  "use strict";
  const ASL = (window.ASL = window.ASL || {});
  const S = {
    html: null, tl: null, slide: 1, step: 0, started: false, black: false,
    W: 1920, H: 1080, scale: 1,
    ptr: { on: false, x: 0, y: 0, tx: 0, ty: 0, t0: 0, kind: "dot", box: null, ax: 0, ay: 0 },
    hudTimer: null, lastT: performance.now()
  };
  ASL.state = S;

  // ---- プラグイン (組み込みだけ。plugins/<id>/page.js が ASL.plugins.register で登録する) ----
  // factory(ctx) が {onTimeline(tl), onSlide(sl, items), onStep(sl, step, items), probe()} を返す。登録順 (= asl.plugins の順) に、
  // ナレーション (asl-narr.js の ASL.onSlide / onStep) の前に呼ぶ (0.10.0。キャラクターを置いてから読み始める)。items は timeline の slides[k].fx.<id> (グラフだけは古い形 slides[k].charts も読む)。
  const PL = { factories: [], live: [] };
  const plItems = (sl, id) => (sl && sl.fx && sl.fx[id]) || (id === "chart" && sl && sl.charts) || [];
  ASL.plugins = {
    register(id, factory) { PL.factories.push({ id, factory }); },
    items: plItems,
    // 次へ進む前に聞く (クイズ・分岐)。プラグインの onBeforeNext({sl, step, leaving}) が "block" (止める) か
    // {slide, step} (行き先) を返せばそれに従う。leaving = このスライドから出るところ (最後の段階の次 / 次のスライドへ)
    beforeNext(leaving) {
      const sl = cur(); if (!sl) return null;
      // 先に、止めるだけのプラグインに聞く (onHold が真なら止める。行き先を決めるプラグインの前に。学習の記録: 在籍番号・見る時間)
      for (const p of PL.live) {
        if (!p.h.onHold) continue;
        try { if (p.h.onHold({ sl, step: S.step, leaving })) return "block"; }
        catch (e) { send("error", { where: "plugin " + p.id + ".onHold", message: String(e) }); }
      }
      for (const p of PL.live) {
        if (!p.h.onBeforeNext) continue;
        try { const r = p.h.onBeforeNext({ sl, step: S.step, leaving }); if (r) return r; }
        catch (e) { send("error", { where: "plugin " + p.id + ".onBeforeNext", message: String(e) }); }
      }
      return null;
    },
    // 代理モードで読み終えて次のスライドへ行く前に待つ (asl-narr.js)。onBeforeLeave(sl) が Promise を返せば待ち、
    // 解決した値が {slide, step} なら行き先、{stay: true} なら留まる
    async beforeLeave(sl) {
      for (const p of PL.live) {
        if (!p.h.onBeforeLeave) continue;
        try { const r = await p.h.onBeforeLeave(sl); if (r) return r; }
        catch (e) { send("error", { where: "plugin " + p.id + ".onBeforeLeave", message: String(e) }); }
      }
      return null;
    },
    // 別のスライドへ移る前に聞く (学習の記録 = 課題を解かずに先のスライドへ飛ばない)。プラグインの onGate(from, to) が
    // スライドの番号を返せば、そこへ行き先を変える。null ならそのまま
    gate(from, to) {
      for (const p of PL.live) {
        if (!p.h.onGate) continue;
        try { const r = p.h.onGate(from, to); if (r) return r; }
        catch (e) { send("error", { where: "plugin " + p.id + ".onGate", message: String(e) }); }
      }
      return null;
    },
    // スライドの一覧から飛べる所の上限 (0.46.0)。プラグインの onReach() がスライドの番号を返せば、それより先へは一覧から飛べない
    // (正解するまで進めないクイズ = 行ったことのある所まで、答えを待っているクイズ = 今のスライドまで、在籍番号の前 = 0 = 動けない)。
    // どれも返さなければ null (どこへでも)。実際に止めるのは今までどおり gate と beforeNext で、これは一覧の見せ方と断りの文のため
    reach() {
      let m = null;
      for (const p of PL.live) {
        if (!p.h.onReach) continue;
        try { const r = p.h.onReach(); if (r != null && isFinite(r)) m = (m == null) ? +r : Math.min(m, +r); }
        catch (e) { send("error", { where: "plugin " + p.id + ".onReach", message: String(e) }); }
      }
      return m;
    },
    // MATLAB からプラグインへの知らせ (htmlComponent の "plugin" {id, name, data}) → そのプラグインの onMessage(name, data)
    deliver(d) {
      for (const p of PL.live) {
        if (p.id !== d.id || !p.h.onMessage) continue;
        try { p.h.onMessage(d.name, d.data); } catch (e) { send("error", { where: "plugin " + p.id + ".onMessage", message: String(e) }); }
      }
    },
    key(e) {                                     // キー: 受け持ったプラグインがあれば true (asl-input.js が先に聞く)
      for (const p of PL.live) { if (p.h.onKey) { try { if (p.h.onKey(e)) return true; } catch (er) { send("error", { where: "plugin " + p.id + ".onKey", message: String(er) }); } } }
      return false;
    },
    has: (id) => PL.factories.some((f) => f.id === id)
  };
  async function startPlugins(tl) {
    PL.live = [];
    for (const f of PL.factories) {
      try { PL.live.push({ id: f.id, h: f.factory({ id: f.id, send: (name, data) => send("plugin", { id: f.id, name, data }) }) || {} }); }
      catch (e) { send("error", { where: "plugin " + f.id, message: String(e) }); }
    }
    const need = ((tl.config && tl.config.plugins) || []).map((p) => p.id || p).filter((id) => !ASL.plugins.has(id));
    if (need.length) { ASL.hudNote(ASL.t("missingPlugin") + need.join(", ")); send("error", { where: "plugins", missing: need }); }
    for (const p of PL.live) if (p.h.onTimeline) { try { await p.h.onTimeline(tl); } catch (e) { send("error", { where: "plugin " + p.id, message: String(e) }); } }
  }
  function probePlugins() {                       // ping への返事に載せる (確認・テスト用。各プラグインの probe())
    const out = {};
    for (const p of PL.live) { try { out[p.id] = p.h.probe ? p.h.probe() : true; } catch (e) { out[p.id] = String(e); } }
    return out;
  }
  function callPlugins(what, sl, step) {
    for (const p of PL.live) {
      const fn = p.h[what]; if (!fn) continue;
      try { what === "onStep" ? fn(sl, step, plItems(sl, p.id)) : fn(sl, plItems(sl, p.id)); }
      catch (e) { send("error", { where: "plugin " + p.id + "." + what, message: String(e) }); }
    }
  }
  const $ = (id) => document.getElementById(id);
  window.addEventListener("error", (e) => send("error", { where: "js", message: String(e.message), line: e.lineno }));
  const COLORS = { red: "#e53935", orange: "#fb8c00", green: "#43a047", blue: "#1e88e5", yellow: "#fdd835" };

  // ---------- MATLAB bridge ----------
  function send(name, data) {
    try { if (S.html && S.html.sendEventToMATLAB) S.html.sendEventToMATLAB(name, data || {}); } catch (e) { /* standalone */ }
  }
  ASL.send = send;
  // ---------- resources for standalone / PWA ----------
  // window.ASL_DATA  = {timeline, characters: {"media/characters/<id>/character.json": json}}  (fetch の代わり。file:// では fetch できない)
  // window.ASL_FILES = {"media/slides/slide01.png": "data:…" | "blob:…"}                         (1 ファイル HTML / PWA)
  // window.ASL_BASE  = "talk1_files/"  (共通のスクリプトを 1 か所に置き、素材を資料ごとのフォルダに分けるとき)
  ASL.res = function (p) {
    if (!p || /^(data:|blob:|https?:)/.test(p)) return p;
    const f = window.ASL_FILES; if (f && f[p]) return f[p];
    return (window.ASL_BASE || "") + p;
  };
  const stamp = (u, v) => (/^(data:|blob:)/.test(u) ? u : u + "?v=" + v);
  function mirror() {
    const st = { slide: S.slide, step: S.step };
    try { if (S.html) S.html.Data = st; } catch (e) { /* ignore */ }
    send("state", st);
  }

  // MATLAB の string は 1 要素の配列 (["show"]) で届くので、文字列の 1 要素の配列は文字列に戻す (char で送ったものはそのまま)
  function norm(v) {
    if (Array.isArray(v)) { if (v.length === 1 && typeof v[0] === "string") return v[0]; return v.map(norm); }
    if (v && typeof v === "object") { const o = {}; for (const k of Object.keys(v)) o[k] = norm(v[k]); return o; }
    return v;
  }
  ASL.norm = norm;
  window.setup = function (htmlComponent) {
    S.html = htmlComponent;
    { const b = $("helpBtn"); if (b) b.classList.add("off"); }     // 発表窓 (MATLAB) では ? ボタンを出さない (キーはそのまま使える)
    if (typeof navTools === "function") navTools();                 // ? の下の小さなボタンも
    const on = (name, fn) => htmlComponent.addEventListener(name, (e) => fn(norm(e.Data) || {}));
    on("goto", (d) => goto(d.slide, d.step, false));
    on("live", (d) => { if (ASL.onLive) ASL.onLive(d); });             // MATLAB のコードのプラグイン (plugins/live)
    on("plugin", (d) => ASL.plugins.deliver(d));                      // MATLAB → 組み込みのプラグイン (学習の記録の読み込みなど)
    on("reload", () => { try { location.reload(); } catch (e) { load(); } });
    on("black", (d) => setBlack(!!d.on));
    on("pointer", (d) => showPointer(d));
    on("hidePointer", () => hidePointer());
    on("act", (d) => { if (ASL.onAct) ASL.onAct(d); });
    on("say", (d) => { if (ASL.onSay) ASL.onSay(d); });
    on("mic", (d) => { if (ASL.onMic) ASL.onMic(d); });
    on("chart", (d) => { if (ASL.onChart) ASL.onChart(d); });
    on("ping", (d) => send("pong", Object.assign({}, d, { slide: S.slide, step: S.step, subtitle: S.subOn, overview: { enabled: S.ovEnabled, on: S.ovOn, sel: S.ovSel, cols: S.ovCols, n: $("ovGrid") ? $("ovGrid").children.length : 0 }, nav: ASL.navProbe ? ASL.navProbe() : null, plugins: probePlugins() })));
    on("simKey", (d) => { if (ASL.simKey) ASL.simKey(d.key, d.shift); });
    on("simSwipe", (d) => { if (ASL.simSwipe) ASL.simSwipe(+d.dx || 0, +d.hold || 0); });   // テスト用 (タッチで払う・長押し)
    on("focus", () => { window.focus(); document.body.focus(); });
    on("start", () => start());                                      // 「クリックして始めます」を MATLAB から (録画・自動進行)
    on("hud", (d) => { S.hudOff = !d.on; if (S.hudOff) $("hud").classList.add("hidden"); });   // 録画のときは HUD を出さない
    on("recording", (d) => { S.recording = !!d.on; });   // 録画の間はキー・クリック・ホイールを受け付けない (Esc は「録画を止める」。asl-input.js)
    if (!window.ASL_DEFER) load();                 // PWA は .aslpres を読んでから ASL.load() を呼ぶ
  };
  // Standalone (opened in a browser for development)
  document.addEventListener("DOMContentLoaded", () => { fit(); if (!S.html && !window.ASL_DEFER) setTimeout(() => { if (!S.tl && !S.loading) load(); }, 300); });

  // ---------- timeline ----------
  async function load() {
    if (S.loading) return;                           // 2 回走らせない (uihtml の setup と DOMContentLoaded の両方から来ることがある)
    S.loading = true; S.ready = false; S.gen = (S.gen || 0) + 1;   // gen: 別の資料を開いたら、前の資料の timer・待ちを無効にする印
    try {
      // 前の資料 (PWA で別の .aslpres を開いたとき) を止める: 読み上げ・声・吹き出し・暗転
      if (ASL.narr && ASL.narr.cancel) ASL.narr.cancel();
      if (ASL.cast && ASL.cast.chars) for (const id of Object.keys(ASL.cast.chars)) { const ch = ASL.cast.chars[id]; if (ch.stopTalk) ch.stopTalk(); }
      try { const a = $("voice"); a.pause(); a.removeAttribute("src"); } catch (e) { /* ignore */ }
      $("bubbles").innerHTML = "";
      setBlack(false);
      if (window.ASL_DATA && window.ASL_DATA.timeline) S.tl = window.ASL_DATA.timeline;      // 埋め込み (standalone / PWA)
      else { const r = await fetch("timeline.json?v=" + Date.now(), { cache: "no-store" }); S.tl = await r.json(); }
    } catch (e) { S.loading = false; send("error", { where: "load", message: String(e) }); return; }
    S.slide = Math.max(1, Math.min(S.tl.slides.length, S.slide)); S.step = 0;
    $("slide").removeAttribute("src");
    S.W = (S.tl.size && S.tl.size[0]) || 1920; S.H = (S.tl.size && S.tl.size[1]) || 1080;
    const c = S.tl.config || {};
    document.documentElement.style.setProperty("--pc", COLORS[c.pointerColor] || c.pointerColor || COLORS.red);
    S.ptr.kind = c.pointerShape || "dot";
    S.ptr.size = c.pointerSize || 20;
    applyLang(c);
    { const sh = $("startHelp"); if (sh) sh.style.display = window.ASL_FILES && !window.ASL_DEFER && !S.html ? "" : "none"; }   // 開き方の案内は 1 ファイルの HTML だけ (発表窓・PWA・フォルダでは要らない)
    placeLogo(c);
    placeCredit(c);
    S.subLangs = null;                             // 見る人が選んだ字幕の言語 (A キー)。資料を読み直したら設定に戻す
    S.ovEnabled = !!c.slideOverview && c.slideOverview !== 0;   // スライドの一覧 (T・右上の ▦) を使える資料か (0.46.0。古い timeline には無いので使えない)
    if (S.ovOn) { S.ovPaused = false; S.ovOn = false; const ov = $("overview"); if (ov) ov.classList.add("hidden"); $("root").classList.remove("ov-on"); }
    S.subOn = c.subtitle !== "off";                // 設定の［字幕］が「出さない」なら読み上げの字幕も始めは隠す (S キーで出せる。古い timeline は項目が無いので出す)
    fit();
    if (ASL.onTimeline) { try { await ASL.onTimeline(S.tl); } catch (e) { send("error", { where: "onTimeline", message: String(e) }); } }
    await startPlugins(S.tl);
    placeCredit(c);                                // 姿の包みを読んだ後に、生成 AI の似顔絵の表示も足す
    if (typeof navTools === "function") navTools();   // 字幕の言語のボタン (あA) は、資料に両方の言語があるときだけ出す
    S.ready = true; S.loading = false;
    $("slide").removeAttribute("src");             // 読み込みの途中の goto で描かれていても、ここで必ず onSlide を通す
    send("ready", { n: S.tl.slides.length });
    goto(S.slide, S.step, false);
    if (!S.looping) { S.looping = true; requestAnimationFrame(frame); }
  }
  ASL.load = load;                                   // PWA が .aslpres を読んだあとに呼ぶ

  // ---------- page language (config.pageLang: "ja" 既定 / "en") ----------
  // index.html の data-i18n の要素と、ページが出すお知らせ (ASL.t) を差し替える。日本語は index.html と下の ja に書く
  const I18N = {
    ja: {
      locked: "🔒 読み終えるまでお待ちください",
      missingPlugin: "この資料には、このビューワーに無い部品があります（表示しません）: ",
      narrOn: "🗣 メインの声で読む (N で切り替え)",
      narrOnTakes: "🎙 吹き込みの声で進む (N で切り替え)",
      voiceSynth: "。声は合成音声",
      buddyOff: "🔇 サブの声を止めています (M で戻す)",
      helpBtn: "キー操作の一覧 (? / H)",
      navPrev: "前へ (←)", navNext: "次へ (→)", toolSub: "字幕 (S)", toolNarr: "メインの声の読み上げ (N)", toolFs: "全画面 (F)", toolPause: "一時停止・続ける (K)", toolLang: "字幕の言語 (A)", toolRate: "再生の速度 (< >)", toolLoop: "リピート再生 (R)", toolList: "スライドの一覧 (T)",
      subLangJa: "字幕: 日本語 (A で切り替え)", subLangEn: "字幕: English (A で切り替え)", subLangBoth: "字幕: 日本語 + English (A で切り替え)",
      paused: "⏸ 一時停止中（K か右上の ▶ で続ける）",
      rate: "再生の速度 ×{r} (< > で変える)",
      loopOn: "リピート再生 on (最後のスライドの後、最初から続ける)", loopOff: "リピート再生 off",
      ovGate: "🔒 このスライドへは、まだ進めません（課題に答えてから）",
      noFs: "このブラウザはページを全画面にできません (iPhone など)。横向きにするか、ホーム画面に追加して開いてください",
      startTap: "タップして始めます"
    },
    en: {
      locked: "🔒 Please wait until the reading ends",
      missingPlugin: "This file uses parts this viewer does not have (not shown): ",
      narrOn: "🗣 The main voice reads (N to toggle)",
      narrOnTakes: "🎙 Plays the recorded voice (N to toggle)",
      voiceSynth: "; the voice is synthesized",
      buddyOff: "🔇 Assistant's voice muted (M to unmute)",
      helpBtn: "List of keys (? / H)",
      navPrev: "Back (←)", navNext: "Next (→)", toolSub: "Subtitles (S)", toolNarr: "Main voice reading (N)", toolFs: "Full screen (F)", toolPause: "Pause / resume (K)", toolLang: "Subtitle language (A)", toolRate: "Playback speed (< >)", toolLoop: "Repeat (R)", toolList: "Slide overview (T)",
      ovTitle: "Slide overview &nbsp; <span>Click, or choose with the arrows and press Enter, to go to that slide &nbsp; Esc / T / ✕ to close</span>",
      subLangJa: "Subtitles: 日本語 (A to switch)", subLangEn: "Subtitles: English (A to switch)", subLangBoth: "Subtitles: 日本語 + English (A to switch)",
      paused: "⏸ Paused (K or ▶ at the top right to resume)",
      rate: "Playback speed ×{r} (< > to change)",
      loopOn: "Repeat on (after the last slide, start again from the first)", loopOff: "Repeat off",
      ovGate: "🔒 You cannot go to this slide yet (answer the quiz first)",
      noFs: "This browser cannot show the page full screen (e.g. iPhone). Turn the phone sideways, or add the page to the home screen",
      startTap: "Tap to start",
      startMsg: "Click to start",
      startKeys: "Click / → / Space: next &nbsp;&nbsp; Right-click / ←: back &nbsp;&nbsp; The mouse wheel works too<br>" +
        "Shift+click: pointer &nbsp; Shift+←→: slides &nbsp; F: full screen &nbsp; B: black &nbsp; L: logo &nbsp; Esc: leave full screen<br>" +
        "<b>? or H: list of keys</b>",
      startHelp: "If nothing moves or there is no sound, open the file again in a browser (Edge, Chrome, Safari). For a file in Teams, use […] next to its name: on a PC, [Open] → [Open in app]; on a phone, [Send a copy] → Edge",
      helpTitle: "Keys",
      helpTable:
        "<tr><th>Next</th><td>Click / → / Space / Enter / PageDown / wheel</td></tr>" +
        "<tr><th>Back</th><td>Right-click / ← / Backspace / PageUp / wheel</td></tr>" +
        "<tr><th>Next / previous slide</th><td>↓ / ↑ (Shift+→ / ←)</td></tr>" +
        "<tr><th>First / last</th><td>Home / End</td></tr>" +
        "<tr><th>Pointer</th><td>Shift+click (P hides it)</td></tr>" +
        "<tr><th>Touch</th><td>Tap: next &nbsp; ‹ › at the sides &nbsp; Swipe left / right: next / back &nbsp; Long press: pointer</td></tr>" +
        "<tr><th>Full screen</th><td>F (Esc to leave)</td></tr>" +
        "<tr><th>Black screen</th><td>B</td></tr>" +
        "<tr><th>Subtitles</th><td>S (show / hide) &nbsp; A (日本語 / English / both; when the material has both)</td></tr>" +
        "<tr><th>Main voice (reading)</th><td>N (on / off, when the main voice reads)</td></tr>" +
        "<tr><th>Pause</th><td>K or ⏸ at the top right (resume from where it stopped)</td></tr>" +
        "<tr><th>Playback speed</th><td>&lt; / &gt; or ×1 at the top right (×0.75 – ×2; the pitch stays)</td></tr>" +
        "<tr><th>Repeat</th><td>R or 🔁 at the top right (after the last slide, start again from the first)</td></tr>" +
        "<tr><th>Slide overview</th><td>T or ▦ at the top right (when turned on for the material; click or Enter to go to a slide)</td></tr>" +
        "<tr><th>Assistant's voice</th><td>M (on / off; bubbles stay)</td></tr>" +
        "<tr><th>Character / logo</th><td>C / L (show / hide)</td></tr>" +
        "<tr><th>Chart</th><td>[ / ] (change the parameter, or highlight a series)</td></tr>" +
        "<tr><th>Background motion</th><td>G (stop / move)</td></tr>" +
        "<tr><th>Quiz</th><td>Click a choice, or press its number (1–9)</td></tr>" +
        "<tr><th>Open another file</th><td>O (browser / PWA)</td></tr>" +
        "<tr><th>This list</th><td>? or H (click or Esc to close)</td></tr>"
    }
  };
  S.lang = "ja";
  ASL.t = (k) => { const d = I18N[S.lang] || I18N.ja; return d[k] != null ? d[k] : (I18N.ja[k] != null ? I18N.ja[k] : k); };
  function applyLang(c) {
    S.lang = (c.pageLang && I18N[c.pageLang]) ? c.pageLang : "ja";
    document.documentElement.lang = S.lang;
    const d = I18N[S.lang];
    document.querySelectorAll("[data-i18n]").forEach((e) => {
      if (!e.dataset.ja) e.dataset.ja = e.innerHTML;                           // index.html の日本語を覚えておく (次に日本語の資料を開いたら戻す)
      const v = S.lang === "ja" ? e.dataset.ja : d[e.dataset.i18n]; if (v != null) e.innerHTML = v;
    });
    const hb = $("helpBtn"); if (hb) hb.title = ASL.t("helpBtn");
    for (const id of ["navPrev", "navNext", "toolSub", "toolNarr", "toolFs", "toolPause", "toolLang", "toolRate", "toolLoop", "toolList"]) { const b = $(id); if (b) b.title = ASL.t(id); }
    { const pm = $("pauseMark"); if (pm) pm.textContent = ASL.t("paused"); }
    if (S.nav && S.nav.coarse) { const m = document.querySelector("#start .m"); if (m) m.textContent = ASL.t("startTap"); }   // 指の端末では「タップして」
  }

  // ---------- logo (MSIP Lab) ----------
  // 見えているキャラクターが立つ下の隅 (足元の x。スライドの @char で動くので、スライドごとに見る)
  function charCorners() {
    const out = new Set(), chars = (ASL.cast && ASL.cast.chars) || {};
    for (const id of Object.keys(chars)) {
      const ch = chars[id]; if (!ch.visible || !ch.pos) continue;
      if (ch.pos.x < S.W * 0.4) out.add("bottomleft"); else if (ch.pos.x > S.W * 0.6) out.add("bottomright");
    }
    return out;
  }
  ASL.charCorners = charCorners;
  // ロゴの隅: 設定の隅にキャラクターが立つなら、空いている隅 (右下 → 左下 → 右上) に移す
  function logoCorner(c) {
    const want = c.logo || "off";
    if (want === "off") return want;
    const busy = charCorners();
    if (!busy.has(want)) return want;
    return ["bottomright", "bottomleft", "topright"].find((w) => !busy.has(w));
  }
  ASL.logoCorner = logoCorner;
  function placeLogo(c) {
    const el = $("logo");
    if (!c.logoSrc || (c.logo || "off") === "off") { el.classList.remove("on"); el.removeAttribute("src"); return; }
    el.src = ASL.res(c.logoSrc);
    el.style.setProperty("--logo-op", c.logoOpacity == null ? 0.75 : c.logoOpacity);
    moveLogo(c);
    el.classList.add("on");
  }
  function moveLogo(c) {
    const el = $("logo"), where = logoCorner(c), m = 26;
    el.style.left = el.style.right = el.style.top = el.style.bottom = "auto";
    if (where === "topright") { el.style.top = m + "px"; el.style.right = m + "px"; }
    else if (where === "bottomright") { el.style.bottom = (m + 62) + "px"; el.style.right = m + "px"; }   // HUD の上
    else { el.style.bottom = m + "px"; el.style.left = m + "px"; }
  }
  // スライドを出した後 (キャラクターを置いた後) に、ロゴと音声合成の表示の隅を決め直す (L キーの出し入れはそのまま)
  function placeCorners() {
    const c = S.tl.config || {};
    if (c.logoSrc && (c.logo || "off") !== "off") moveLogo(c);
    creditCorner(c);
  }
  // 使った音声合成の明示 (config.ttsCredit。声を合成したときだけ入る)。左下にロゴかキャラクターがあるときは左上に
  // 生成 AI で作った姿の明示 (包みの notice / noticeEn。0.26.0)。all = false なら今舞台に見えている姿だけ
  function figureNotices(all) {
    const C = ASL.cast || {}, out = [];
    for (const id of Object.keys(C.chars || {})) {
      const ch = C.chars[id], pkg = (C.pkgs || {})[id];
      if (!pkg || (!all && !ch.visible)) continue;
      let t = (S.lang === "en" && pkg.noticeEn) ? pkg.noticeEn : (pkg.notice || "");
      // 似顔絵のメインが音声合成で読むときは、本人の声ではないことも添える (吹き込みなら本人の声なので添えない)
      if (t && id === "main" && ((S.tl && S.tl.config) || {}).narrator === "character") t += ASL.t("voiceSynth");
      if (t && !out.includes(t)) out.push(t);
    }
    return out;
  }
  function creditText(c, all) { return [c.ttsCredit || "", ...figureNotices(all)].filter((x) => x).join(" / "); }
  function placeCredit(c) {
    const t = creditText(c, true);
    const el = $("ttsCredit"), st = $("startCredit"), hc = $("helpCredit");
    if (st) st.textContent = t;
    if (hc) hc.textContent = t;
    if (el) creditCorner(c);
  }
  function creditCorner(c) {
    const el = $("ttsCredit"); if (!el) return;
    el.textContent = creditText(c, false);
    const top = (!!c.logoSrc && logoCorner(c) === "bottomleft") || charCorners().has("bottomleft");
    el.classList.toggle("top", top);
    // 4:3 などで左に黒帯があるときは、その幅の中で折り返す (スライドに重ねない)。左上では ? ボタンの下に置いて帯の幅を使う
    // (left: 60px のままだと、帯の幅で折り返してもスライドにはみ出した)。cb は今のスライドのもの (背景の余白で変わる)
    const sl = S.tl && S.tl.slides.length ? (S.tl.slides[S.slide - 1] || S.tl.slides[0]) : null;
    const band = !!(sl && sl.cb && sl.cb[0] >= 160);
    el.style.left = top && band ? "12px" : "";
    el.style.top = top && band ? "60px" : "";
    el.style.maxWidth = band ? (sl.cb[0] - 24) + "px" : "";
  }
  ASL.setLogo = (on) => $("logo").classList.toggle("on", !!on);
  ASL.hudNote = (t) => { $("hudMic").textContent = t || ""; };
  // 1.5 秒 (ms を渡せばその時間) だけ HUD に知らせを出す (録画で HUD を消しているときは出さない。終わったら前の表示に戻す)
  ASL.flashHud = (t, ms) => {
    if (S.hudOff) return;
    const el = $("hudMic"), h = $("hud"), prev = el.dataset.keep != null ? el.dataset.keep : el.textContent;
    el.dataset.keep = prev; el.textContent = t || "";
    h.classList.remove("hidden");
    clearTimeout(S.flashT);
    S.flashT = setTimeout(() => { el.textContent = el.dataset.keep || ""; delete el.dataset.keep; h.classList.add("hidden"); }, ms || 1500);
  };

  function fit() {
    const w = window.innerWidth, h = window.innerHeight;
    S.scale = Math.min(w / S.W, h / S.H);
    const st = $("stage");
    st.style.width = S.W + "px"; st.style.height = S.H + "px";
    st.style.transform = "translate(" + (-S.W / 2) + "px," + (-S.H / 2) + "px) scale(" + S.scale + ")";
    st.style.left = "50%"; st.style.top = "50%";
    st.style.transformOrigin = (S.W / 2) + "px " + (S.H / 2) + "px";
    placeNav();                                      // 左右の矢印 (窓の画素で置く)
  }
  window.addEventListener("resize", fit);

  // ---------- navigation ----------
  function cur() { return S.tl ? S.tl.slides[S.slide - 1] : null; }
  function goto(k, step, notify) {
    if (!S.tl) return;
    if (!S.ready) { S.slide = k | 0 || S.slide; S.step = step | 0; return; }   // 読み込みの途中は位置だけ覚える (読み終えたら goto する)
    const n = S.tl.slides.length;
    k = Math.max(1, Math.min(n, k | 0));
    if (k !== S.slide) { const g = ASL.plugins.gate(S.slide, k); if (g && g !== k) { if (g === S.slide) { hud(); return; } k = Math.max(1, Math.min(n, g | 0)); step = 0; } }
    const sl = S.tl.slides[k - 1];
    step = Math.max(0, Math.min(sl.nSteps, step | 0));
    const changedSlide = (k !== S.slide);
    // 読み上げのあるスライドに途中の段階から入ったら (← で前のスライドの最後の段階へ戻ったときなど)、段階 0 から始める。
    // 読み上げは最初から読み直して印の時刻で段階を進めるので、途中の段階のセリフ (@cue の say) が 2 度言われていた
    if (changedSlide && step > 0 && ASL.narr && ASL.narr.willRead && ASL.narr.willRead(sl)) step = 0;
    S.slide = k; S.step = step;
    if (changedSlide || !$("slide").getAttribute("src")) {
      $("slide").src = stamp(ASL.res(sl.img), S.tl.generator || "");
      placeSlide(sl);
      hidePointer(true);
      if (ASL.onSlideBegin) ASL.onSlideBegin(sl);   // ナレーションが前のスライドの読み上げをやめ、このスライドを読むなら「読み上げ中」にする
      callPlugins("onSlide", sl);                    // プラグイン (キャラクター・グラフ…。@say は読み上げの後に回る) → ナレーション (asl-narr.js) の順
      if (ASL.onSlide) ASL.onSlide(sl);
      placeCorners();                                // キャラクターの立つ隅を避けて、ロゴと音声合成の表示を置き直す
      placeNav();                                    // 左右の矢印はスライドの範囲 (cb) の左右の余白に
    }
    applyStep(sl, step, changedSlide);
    hud();
    mirror();
    if (notify !== false) { send("key", { slide: S.slide, step: S.step }); if (ASL.onUserNav) ASL.onUserNav(k, step, changedSlide); }
  }
  // スライドの画像 (舞台と同じ大きさで、黒帯を含む) から、スライドの部分 (cbImg) だけを cb の位置に描く。
  // 黒帯は透けて、後ろ (舞台の黒、背景のプラグイン) が見える。cb が cbImg より小さければ縮める (背景の余白 margin)。
  function placeSlide(sl) {
    const im = $("slide"), W = S.W, H = S.H;
    const cb = sl.cb || [0, 0, W, H], ci = sl.cbImg || cb;
    const s = cb[2] / Math.max(1, ci[2]);
    Object.assign(im.style, { width: (W * s) + "px", height: (H * s) + "px", left: (cb[0] - ci[0] * s) + "px", top: (cb[1] - ci[1] * s) + "px",
      clipPath: "inset(" + (ci[1] / H * 100) + "% " + ((W - ci[0] - ci[2]) / W * 100) + "% " + ((H - ci[1] - ci[3]) / H * 100) + "% " + (ci[0] / W * 100) + "%)" });
  }
  function applyStep(sl, step, fresh) {
    // pointer: last pointer event with its step <= current step decides
    let ev = null;
    for (const p of (sl.pointer || [])) if (p.step <= step) ev = p;
    if (!ev || step === 0) hidePointer(fresh);
    else if (ev.kind === "hide") hidePointer();
    else showPointer(ev);
    callPlugins("onStep", sl, step);
    if (ASL.onStep) ASL.onStep(sl, step);
  }
  function next() {
    const sl = cur(); if (!sl) return;
    const r = ASL.plugins.beforeNext(S.step >= sl.nSteps);
    if (r === "block") return;
    if (r && r.stay) { hud(); return; }
    if (r && r.slide) { if (r.slide === S.slide) $("slide").removeAttribute("src"); goto(r.slide, r.step || 0); return; }   // 同じ枚へなら入り直す
    if (S.step < sl.nSteps) goto(S.slide, S.step + 1);
    else if (S.slide < S.tl.slides.length) goto(S.slide + 1, 0);
    else hud();
  }
  function prev() {
    const sl = cur(); if (!sl) return;
    if (S.step > 0) goto(S.slide, S.step - 1);
    else if (S.slide > 1) { const p = S.tl.slides[S.slide - 2]; goto(S.slide - 1, p.nSteps); }
  }
  ASL.goto = goto; ASL.next = next; ASL.prev = prev;
  ASL.nextSlide = () => {
    if (!S.tl) return;
    const r = ASL.plugins.beforeNext(true);
    if (r === "block" || (r && r.stay)) return;
    if (r && r.slide) { if (r.slide === S.slide) $("slide").removeAttribute("src"); goto(r.slide, r.step || 0); return; }
    goto(Math.min(S.tl.slides.length, S.slide + 1), 0);
  };
  ASL.prevSlide = () => goto(Math.max(1, S.slide - 1), 0);
  ASL.first = () => goto(1, 0);
  ASL.last = () => { if (S.tl) goto(S.tl.slides.length, 0); };

  // ---------- pointer (page ratio -> stage px via cb) ----------
  function toStage(x, y) {
    const sl = cur(); const cb = (sl && sl.cb) || [0, 0, S.W, S.H];
    return [cb[0] + x * cb[2], cb[1] + y * cb[3]];
  }
  function toPage(px, py) {
    const sl = cur(); const cb = (sl && sl.cb) || [0, 0, S.W, S.H];
    return [(px - cb[0]) / cb[2], (py - cb[1]) / cb[3]];
  }
  ASL.toStage = toStage; ASL.toPage = toPage;

  function showPointer(ev) {
    if (ev.kind === "hide" || ev.x == null || isNaN(ev.x)) { hidePointer(); return; }
    const [px, py] = toStage(ev.x, ev.y);
    const p = S.ptr;
    if (!p.on) { p.x = px; p.y = py; }
    p.ax = p.x; p.ay = p.y; p.tx = px; p.ty = py; p.t0 = performance.now(); p.on = true;
    p.box = ev.box && !isNaN(ev.box[0]) ? ev.box : null;
    p.kind = (S.tl && S.tl.config && S.tl.config.pointerShape) || "dot";
    drawPointer();
    if (ASL.onPointer) ASL.onPointer(ev);
  }
  function hidePointer(immediate) {
    S.ptr.on = false;
    if (immediate) { $("ptr").setAttribute("opacity", "0"); $("spotShade").setAttribute("opacity", "0"); }
  }
  ASL.showPointer = showPointer; ASL.hidePointer = hidePointer;

  function smooth(u) { u = Math.max(0, Math.min(1, u)); return u * u * (3 - 2 * u); }
  function drawPointer() {
    const p = S.ptr, g = $("ptr");
    const sz = (p.size || 20) * (S.H / 1080);
    const col = getComputedStyle(document.documentElement).getPropertyValue("--pc").trim() || "#e53935";
    let inner = "";
    if (p.kind === "ring" && p.box) {
      const [x0, y0] = toStage(p.box[0], p.box[1]), [x1, y1] = toStage(p.box[2], p.box[3]);
      const rx = Math.max(sz, (x1 - x0) / 2 + sz * 0.8), ry = Math.max(sz * 0.8, (y1 - y0) / 2 + sz * 0.5);
      inner = '<ellipse rx="' + rx + '" ry="' + ry + '" fill="none" stroke="' + col + '" stroke-width="' + (sz * 0.25) + '" opacity="0.9"/>';
    } else if (p.kind === "underline" && p.box) {
      const [x0] = toStage(p.box[0], p.box[1]), [x1, y1] = toStage(p.box[2], p.box[3]);
      const w = Math.max(sz * 2, x1 - x0 + sz);
      const dy = (y1 - p.ty) + sz * 0.15;
      inner = '<rect x="' + (-w / 2) + '" y="' + dy + '" width="' + w + '" height="' + (sz * 0.35) + '" fill="' + col + '" opacity="0.75" rx="' + (sz * 0.1) + '"/>';
    } else if (p.kind === "arrow") {
      const L = sz * 3.2;
      inner = '<g transform="rotate(-35)"><line x1="' + L + '" y1="0" x2="' + (sz * 0.6) + '" y2="0" stroke="' + col + '" stroke-width="' + (sz * 0.32) + '" stroke-linecap="round"/>' +
        '<polygon points="0,0 ' + (sz * 1.2) + ',' + (-sz * 0.6) + ' ' + (sz * 1.2) + ',' + (sz * 0.6) + '" fill="' + col + '"/></g>';
    } else if (p.kind === "spotlight") {
      inner = "";
    } else {
      inner = '<circle r="' + (sz * 1.6) + '" fill="url(#dotGrad)"/>';
    }
    g.innerHTML = inner;
    const hole = $("spotHole");
    if (p.kind === "spotlight") {
      let rx = sz * 5, ry = sz * 3;
      if (p.box) { const [x0, y0] = toStage(p.box[0], p.box[1]), [x1, y1] = toStage(p.box[2], p.box[3]); rx = (x1 - x0) / 2 + sz * 2; ry = (y1 - y0) / 2 + sz * 1.5; }
      hole.setAttribute("rx", rx); hole.setAttribute("ry", ry);
    } else { hole.setAttribute("rx", 0); hole.setAttribute("ry", 0); }
  }
  function updatePointer(now) {
    const p = S.ptr, g = $("ptr"), shade = $("spotShade");
    const u = smooth((now - p.t0) / 300);
    p.x = p.ax + (p.tx - p.ax) * u; p.y = p.ay + (p.ty - p.ay) * u;
    const op = parseFloat(g.getAttribute("opacity") || "0");
    const target = p.on ? 1 : 0;
    const nop = op + (target - op) * Math.min(1, (now - S.lastT) / 150);
    g.setAttribute("opacity", nop.toFixed(3));
    g.setAttribute("transform", "translate(" + p.x.toFixed(1) + "," + p.y.toFixed(1) + ")");
    if (p.kind === "spotlight") {
      shade.setAttribute("opacity", (0.55 * nop).toFixed(3));
      $("spotHole").setAttribute("cx", p.x); $("spotHole").setAttribute("cy", p.y);
    } else shade.setAttribute("opacity", "0");
  }

  // ---------- HUD / black ----------
  function hud() {
    const sl = cur(); if (!sl || S.hudOff) return;
    $("hudSlide").textContent = S.slide + " / " + S.tl.slides.length;
    let dots = "";
    for (let i = 1; i <= sl.nSteps; i++) dots += '<span class="dot' + (i <= S.step ? " on" : "") + '"></span>';
    $("hudSteps").innerHTML = dots;
    const h = $("hud"); h.classList.remove("hidden");
    clearTimeout(S.hudTimer); S.hudTimer = setTimeout(() => h.classList.add("hidden"), S.hudHover ? 4000 : 2000);
  }
  // 段階の丸をクリックすると、その段階へ (読み上げはその段階の印の時刻から読み直す = asl-narr.js の onUserNav。0.36.0)。スライドの番号をクリックすると段階 0 (始め) から。
  // 舞台のクリック (次へ) にはしない。右下にマウスを近づけるとインジケータを出す
  {
    const h = $("hud");
    h.addEventListener("mousedown", (e) => {
      e.stopPropagation(); e.preventDefault();
      if (!S.started || S.recording || h.classList.contains("hidden")) return;
      const dots = [...$("hudSteps").children], i = dots.indexOf(e.target);
      if (i >= 0) goto(S.slide, i + 1);
      else if (e.target === $("hudSlide")) goto(S.slide, 0);
      else return;
      document.body.focus();
    });
    h.addEventListener("contextmenu", (e) => { e.stopPropagation(); e.preventDefault(); });
    window.addEventListener("mousemove", (e) => {
      if (!S.started || S.recording || S.hudOff) return;
      const near = e.clientX > window.innerWidth - 360 && e.clientY > window.innerHeight - 140;
      if (near && !S.hudHover) { S.hudHover = true; hud(); } else if (!near) S.hudHover = false;
    });
  }
  function setBlack(on) { S.black = on; $("black").classList.toggle("on", on); }
  ASL.toggleBlack = () => setBlack(!S.black);

  // ---------- スライドの一覧 (0.46.0。任意のスライドに飛べる一覧。設定で選ぶ) ----------
  // 設定の［スライドの一覧］(config.slideOverview) が on の資料だけ。T キーか右上の ▦ で舞台いっぱいに縮小図を並べ、クリックか
  // 矢印 + Enter でそのスライドの始め (段階 0) へ。Esc・T・縮小図の外のクリックで閉じる。読み上げの途中で開いたら、開いている間は
  // 一時停止し、動かずに閉じたら続きから読む。先へ飛べる所は「次へ」と同じ決まりで限る (正解するまで進めないときは、
  // 一覧でも先に飛べない): 読み終えるまで先に進めない設定 (narrationLock) では今のスライドまで、
  // プラグインの上限 (ASL.plugins.reach。正解するまで進めないクイズ = 行ったことのある所まで) より先は薄くして選べない。
  // 実際の移動は goto なので、その中の関門 (gate) も今までどおり効く。録画の間・始める前は開かない
  S.ovEnabled = false; S.ovOn = false; S.ovSel = 1; S.ovCols = 1; S.ovPaused = false; S.ovLock = false; S.ovFor = null;
  ASL.overviewEnabled = () => S.ovEnabled;
  ASL.overviewOpen = () => S.ovOn;
  // 開いている間は、右上の小さなボタン・左右の矢印・「一時停止中」の印を隠す (縮小図と重なる。#root.ov-on)
  function ovShow(on) {
    S.ovOn = !!on;
    const el = $("overview"); if (el) el.classList.toggle("hidden", !on);
    const r = $("root"); if (r) r.classList.toggle("ov-on", !!on);
  }
  function ovLayout(n, aspect) {                       // 列の数: スクロールせずに全部入る最小の列 (3〜8)。入らなければ 8 列でスクロール
    const W = S.W - 80, H = S.H - 24 - 30 - 58, gap = 14;
    for (let c = 3; c <= 8; c++) {
      const tw = Math.floor((W - (c - 1) * gap) / c), th = Math.round(tw / aspect);
      if (Math.ceil(n / c) * (th + gap) - gap <= H || c === 8) return { cols: c, tw: tw, th: th };
    }
  }
  ASL.overviewLayout = ovLayout;
  function ovBuild() {
    const g = $("ovGrid"), tl = S.tl; if (!g || !tl) return;
    if (S.ovFor === tl && g.children.length === tl.slides.length) return;   // 同じ資料なら作り直さない (縮小図の読み込みは 1 回)
    S.ovFor = tl; g.innerHTML = "";
    const cb0 = tl.slides[0].cb || [0, 0, S.W, S.H];
    const L = ovLayout(tl.slides.length, cb0[2] / Math.max(1, cb0[3]));
    S.ovCols = L.cols;
    tl.slides.forEach((sl, i) => {
      const d = document.createElement("div"); d.className = "ov-item"; d.dataset.k = String(i + 1);
      d.style.width = L.tw + "px"; d.style.height = L.th + "px";
      // スライドの画像は舞台と同じ大きさ (黒帯を含む) なので、スライドの部分 (cbImg) だけを枠いっぱいに出す (placeSlide と同じ考え方)
      const ci = sl.cbImg || sl.cb || [0, 0, S.W, S.H];
      const s = Math.min(L.tw / Math.max(1, ci[2]), L.th / Math.max(1, ci[3]));
      const im = document.createElement("img"); im.alt = ""; im.draggable = false; im.loading = "lazy";
      im.src = stamp(ASL.res(sl.img), tl.generator || "");
      Object.assign(im.style, { width: (S.W * s) + "px", height: (S.H * s) + "px", left: ((L.tw - ci[2] * s) / 2 - ci[0] * s) + "px", top: ((L.th - ci[3] * s) / 2 - ci[1] * s) + "px" });
      const n = document.createElement("div"); n.className = "n"; n.textContent = String(i + 1);
      d.appendChild(im); d.appendChild(n); g.appendChild(d);
    });
  }
  // 一覧から飛べる上限: 読み終えるまで先に進めない設定なら今のスライドまで、プラグイン (クイズ・学習の記録) の上限と小さいほう
  function ovLimit() {
    const r = ASL.plugins.reach ? ASL.plugins.reach() : null;
    const a = S.ovLock ? S.slide : Infinity, b = (r == null) ? Infinity : r;
    return Math.min(a, b);
  }
  ASL.overviewLimit = ovLimit;
  function ovMark() {
    const g = $("ovGrid"); if (!g) return;
    const lim = ovLimit();
    [...g.children].forEach((d, i) => {
      d.classList.toggle("cur", i + 1 === S.slide);
      d.classList.toggle("sel", i + 1 === S.ovSel);
      d.classList.toggle("locked", i + 1 > lim);
    });
    const d = g.children[S.ovSel - 1];
    if (d && d.scrollIntoView) { try { d.scrollIntoView({ block: "nearest" }); } catch (e) { /* ignore */ } }
  }
  ASL.toggleOverview = (on) => {
    const want = (on === undefined) ? !S.ovOn : !!on;
    if (want === S.ovOn) return;
    if (want && (!S.ovEnabled || !S.tl || !S.ready || !S.started || S.recording)) return;
    const el = $("overview"); if (!el) return;
    const N = ASL.narr;
    if (want) {
      if (S.helpOn) ASL.toggleHelp(false);
      // 「読み終えるまで先に進めない」は、一時停止する前に見る (止めると「読んでいる間」でなくなるので)
      S.ovLock = !!(N && N.on && N.lock && N.running);
      S.ovPaused = false;
      // 読んでいる途中と、読み終えて次へ送るのを待っている間 (timers) は止める。読み上げが無い・キーを待っているスライドでは何もしない
      if (N && N.on && (N.running || (N.timers && N.timers.length)) && !(N.isPaused && N.isPaused()) && ASL.togglePause) { ASL.togglePause(); S.ovPaused = !!(N.isPaused && N.isPaused()); }
      ovBuild(); S.ovSel = S.slide; ovShow(true); ovMark();
    } else {
      ovShow(false);
      if (S.ovPaused) { S.ovPaused = false; if (N && N.isPaused && N.isPaused() && ASL.togglePause) ASL.togglePause(); }   // 動かずに閉じたら続きから
    }
    send("overview", { on: S.ovOn, slide: S.slide });
  };
  // 一覧からスライド k の始めへ。行けないとき (先に進めない・クイズの止め) は一覧を開いたままわけを出す
  ASL.overviewJump = (k) => {
    if (!S.ovOn || !S.tl) return false;
    k = Math.max(1, Math.min(S.tl.slides.length, k | 0));
    if (k !== S.slide && k > ovLimit()) {              // まだ行けないスライド: 一覧は開いたまま、わけを出す (今のスライドの入り直しはできる)
      if (ASL.flashHud) ASL.flashHud(ASL.t(S.ovLock && k > S.slide ? "locked" : "ovGate"), 2500);
      return false;
    }
    S.ovPaused = false;                                // 飛ぶので「続きから」はしない (手で動かしたので一時停止は onUserNav が解く)
    ovShow(false);
    send("overview", { on: false, slide: k });
    if (k === S.slide) $("slide").removeAttribute("src");   // 同じスライドを選んだら入り直す (始めから読み直す)
    goto(k, 0);
    return true;
  };
  // 一覧が開いている間のキー (asl-input.js から)。矢印で選ぶ、Enter・Space で飛ぶ、Esc・T で閉じる。ほかのキーは何もしない
  ASL.overviewKey = (e) => {
    const n = S.tl ? S.tl.slides.length : 0, c = S.ovCols || 1;
    let k = S.ovSel;
    switch (e.key) {
      case "Escape": case "t": case "T": ASL.toggleOverview(false); return;
      case "Enter": case " ": ASL.overviewJump(S.ovSel); return;
      case "ArrowRight": k += 1; break;
      case "ArrowLeft": k -= 1; break;
      case "ArrowDown": case "PageDown": if (k + c <= n) k += c; break;
      case "ArrowUp": case "PageUp": if (k - c >= 1) k -= c; break;
      case "Home": k = 1; break;
      case "End": k = n; break;
      default: return;
    }
    S.ovSel = Math.max(1, Math.min(n, k)); ovMark();
  };
  {
    const el = $("overview");
    if (el) {
      el.addEventListener("mousedown", (e) => {      // 舞台のクリック (次へ) にしない。縮小図ならそこへ、外なら閉じる (右クリックも閉じる)
        e.stopPropagation(); e.preventDefault();
        if (S.recording) return;
        const it = e.target && e.target.closest ? e.target.closest(".ov-item") : null;
        const bar = !it && e.target && e.target.id === "ovGrid" && e.offsetX > e.target.clientWidth;   // スクロールバーをつかんだときは閉じない
        if (bar) return;
        if (it && e.button === 0) ASL.overviewJump(+it.dataset.k); else ASL.toggleOverview(false);
        document.body.focus();
      });
      el.addEventListener("contextmenu", (e) => { e.stopPropagation(); e.preventDefault(); });
    }
  }

  // ---------- start overlay / click ----------
  $("start").addEventListener("click", () => start());
  function start() {
    if (S.started) return;
    S.started = true; $("start").classList.add("hidden");
    document.body.focus();
    send("started", {});
    hud();
    if (ASL.onStarted) ASL.onStarted();
  }
  ASL.start = start;
  // キー操作の一覧 (? / H、左上の ? ボタン)。開いている間のクリック・ホイール・キーは閉じるだけ
  S.helpOn = false;
  ASL.helpOpen = () => S.helpOn;
  ASL.toggleHelp = (on) => {
    S.helpOn = (on === undefined) ? !S.helpOn : !!on;
    const el = $("help"); if (el) el.classList.toggle("hidden", !S.helpOn);
  };
  { const b = $("helpBtn"); if (b) b.addEventListener("click", (e) => { e.stopPropagation(); ASL.toggleHelp(); document.body.focus(); }); }
  ASL.toggleFullscreen = () => {                                      // ブラウザ・PWA 用 (uihtml では MATLAB が窓を全画面にする)
    // iPhone の Safari・Edge にはページの全画面が無い (動画だけ)。iPad の Safari は webkit の名前だけ。
    // できないときは黙らずにわけを出す (押しても何も起きないと分かりにくい)。断られた (Promise の reject) ときも同じ
    const el = document.documentElement, d = document;
    const fsEl = d.fullscreenElement || d.webkitFullscreenElement;
    const req = el.requestFullscreen || el.webkitRequestFullscreen, exit = d.exitFullscreen || d.webkitExitFullscreen;
    const no = () => { if (ASL.flashHud) ASL.flashHud(ASL.t("noFs"), 5000); };
    try {
      const r = fsEl ? (exit && exit.call(d)) : (req ? req.call(el) : no());
      if (r && r.catch) r.catch(no);
    } catch (e) { no(); }
  };
  // ---------- subtitle (narration text; S key toggles. The initial state follows config.subtitle in load) ----------
  S.subOn = true;
  ASL.setSubtitle = (t) => { const el = $("subtitle"); el.textContent = t || ""; el.style.display = (t && S.subOn) ? "" : "none"; };
  ASL.toggleSubtitle = () => { S.subOn = !S.subOn; const el = $("subtitle"); el.style.display = (S.subOn && el.textContent) ? "" : "none"; };
  // 字幕の言語 (A キー・右上の「あA」。0.43.0): 資料に日本語と英語の両方のセリフが
  // あるとき、見る人が 日本語 → English → 両方 と替える。始めは設定の［字幕の言語］。字幕を消していたら、まず今の言語で出す
  S.subLangs = null;
  ASL.subLangs = () => S.subLangs || String(((S.tl && S.tl.config) || {}).subLangs || "none");
  ASL.subLangChoices = () => {
    const has = { ja: false, en: false };
    for (const sl of (S.tl && S.tl.slides) || []) {
      for (const l of ["ja", "en"]) if ((sl.narration && sl.narration.sub && sl.narration.sub[l]) || (sl.text && sl.text[l])) has[l] = true;
    }
    return has.ja && has.en ? ["ja", "en", "ja,en"] : [];
  };
  ASL.cycleSubLang = () => {
    const ch = ASL.subLangChoices(); if (!ch.length) return;
    const now = ASL.subLangs(), i = ch.indexOf(now);
    S.subLangs = (!S.subOn && i >= 0) ? now : ch[(i + 1) % ch.length];
    S.subOn = true;
    if (ASL.onSubLang) ASL.onSubLang(S.subLangs);
    const el = $("subtitle"); if (el) el.style.display = el.textContent ? "" : "none";
    if (ASL.flashHud) ASL.flashHud(ASL.t(S.subLangs === "ja" ? "subLangJa" : S.subLangs === "en" ? "subLangEn" : "subLangBoth"));
    send("subLang", { langs: S.subLangs });
  };
  // Mouse: like PowerPoint — click = next, right click = prev, wheel = next/prev.
  // Shift+click (or middle click) = laser pointer at that spot.
  $("stage").addEventListener("mousedown", (e) => {
    if (S.recording) { e.preventDefault(); return; }   // 録画の間は送らない (うっかりクリックで進むと録画が崩れる)
    document.body.focus();
    if (S.helpOn) { ASL.toggleHelp(false); return; }
    if (S.ovOn) { ASL.toggleOverview(false); return; }
    if (!S.started) { start(); return; }
    if (e.button === 0 && !e.shiftKey) { if (ASL.navLocked && ASL.navLocked()) return; next(); return; }
    if (e.button === 2) { prev(); return; }
    pointAt(e.clientX, e.clientY);
  });
  // 窓の中の位置 (clientX, Y) にポインタを出す (Shift+クリック・中クリック・タッチの長押し)
  function pointAt(cx, cy) {
    const r = $("stage").getBoundingClientRect();
    const px = (cx - r.left) / S.scale, py = (cy - r.top) / S.scale;
    const [x, y] = toPage(px, py);
    if (x < 0 || x > 1 || y < 0 || y > 1) { hidePointer(); send("pointer", { x: NaN, y: NaN }); return; }
    showPointer({ x: x, y: y, kind: "xy", box: null });
    send("pointer", { x: +x.toFixed(4), y: +y.toFixed(4), slide: S.slide, step: S.step });
  }
  $("stage").addEventListener("contextmenu", (e) => e.preventDefault());
  let wheelAcc = 0, wheelT = 0, wheelLock = 0;
  window.addEventListener("wheel", (e) => {
    if (e.target && e.target.closest && e.target.closest("#open, input, textarea")) return;   // PWA の開く画面はふつうにスクロール
    if (S.ovOn) { if (!(e.target && e.target.closest && e.target.closest("#ovGrid"))) e.preventDefault(); return; }   // 一覧はふつうにスクロール (送らない)
    e.preventDefault();
    if (S.helpOn || !S.started || S.recording) return;
    const now = performance.now();
    if (now < wheelLock) return;                     // 送った直後の 400 ms は無視する (前は累積値を印に使っていて、2 つ目の刻みで戻ってしまった)
    if (now - wheelT > 400) wheelAcc = 0;
    wheelT = now; wheelAcc += e.deltaY;
    if (wheelAcc > 40) { wheelAcc = 0; wheelLock = now + 400; if (!(ASL.navLocked && ASL.navLocked())) next(); }
    else if (wheelAcc < -40) { wheelAcc = 0; wheelLock = now + 400; prev(); }
  }, { passive: false });
  // ---------- タッチと左右の矢印 (0.31.0) ----------
  // 左右の端の上下の真ん中に ‹ ›。4:3 のスライドを 16:9 で映すと黒帯 (スライドの左右の余白) の真ん中、余白が狭ければ端に重ねる。
  // 大きさは窓の画素で決める (指で押せる 52 px。舞台と一緒に縮めない)。ふだんはタッチの端末では薄く、マウスでは隠し、
  // さわる・動かすとはっきり出して数秒で戻す。吹き出しが出ている間はもっと薄く。始める前・録画の間は出さない。
  // 右上の小さなボタン (ブラウザ版だけ): 全画面・字幕・メインの声。左右に払うと前・次、長押しでポインタ (Shift+クリックの代わり)
  S.nav = { size: 52, awakeT: 0, longT: 0, lastTouch: 0, inBand: [false, false] };
  function navGo(d) {
    navWake();
    if (S.recording) return;
    if (S.helpOn) { ASL.toggleHelp(false); return; }
    if (S.ovOn) return;                              // 一覧が開いている間は送らない (払ってスクロールするので)
    if (!S.started) { start(); return; }
    if (d > 0) { if (ASL.navLocked && ASL.navLocked()) return; next(); } else prev();
  }
  function navWake(ms) {
    const root = $("root"); root.classList.add("nav-awake");
    clearTimeout(S.nav.awakeT); S.nav.awakeT = setTimeout(() => root.classList.remove("nav-awake"), ms || 2500);
  }
  function placeNav() {
    const p = $("navPrev"), n = $("navNext"); if (!p || !n) return;
    const r = $("stage").getBoundingClientRect(), z = S.nav.size, sl = cur();
    const cb = (sl && sl.cb) || [0, 0, S.W, S.H];
    const left = r.left + cb[0] * S.scale, right = r.left + (cb[0] + cb[2]) * S.scale;   // スライドの左右の端 (窓の画素)
    const rw = window.innerWidth - right;
    const y = r.top + (cb[1] + cb[3] / 2) * S.scale - z / 2;
    S.nav.inBand = [left >= z + 12, rw >= z + 12];
    const lx = S.nav.inBand[0] ? left / 2 - z / 2 : 6;                                   // 余白に入れば余白の真ん中、狭ければ端に重ねる
    const rx = S.nav.inBand[1] ? right + rw / 2 - z / 2 : window.innerWidth - z - 6;
    Object.assign(p.style, { left: lx + "px", top: y + "px" });
    Object.assign(n.style, { left: rx + "px", top: y + "px" });
  }
  function navEl(id, cls, text, fn) {
    const b = document.createElement("button");
    b.id = id; b.className = cls; b.type = "button"; b.textContent = text;
    b.addEventListener("mousedown", (e) => e.stopPropagation());
    b.addEventListener("click", (e) => { e.stopPropagation(); fn(); document.body.focus(); });
    $("root").appendChild(b);
    return b;
  }
  navEl("navPrev", "navbtn", "‹", () => navGo(-1));
  navEl("navNext", "navbtn", "›", () => navGo(+1));
  navEl("toolSub", "toolbtn", "字", () => { navWake(); if (ASL.toggleSubtitle) ASL.toggleSubtitle(); });
  navEl("toolNarr", "toolbtn", "🗣", () => { navWake(); if (ASL.toggleNarration) ASL.toggleNarration(); });
  navEl("toolFs", "toolbtn", "⛶", () => { navWake(); if (ASL.toggleFullscreen) ASL.toggleFullscreen(); });
  navEl("toolPause", "toolbtn", "⏸", () => { navWake(); if (ASL.togglePause) ASL.togglePause(); });   // 一時停止 (読み上げのとき。0.42.0)
  navEl("toolLang", "toolbtn", "あA", () => { navWake(); ASL.cycleSubLang(); });                       // 字幕の言語 (日本語と英語の両方があるときだけ。0.43.0)
  navEl("toolRate", "toolbtn", "×1", () => { navWake(); if (ASL.stepRate) ASL.stepRate(0); });       // 再生の速度 (押すたびに ×0.75 → ×1 → … → ×2 → ×0.75。0.44.0)
  navEl("toolLoop", "toolbtn", "🔁", () => { navWake(); if (ASL.toggleLoop) ASL.toggleLoop(); });   // リピート再生 (on のとき明るく。0.45.0)
  navEl("toolList", "toolbtn", "▦", () => { navWake(); ASL.toggleOverview(); });                  // スライドの一覧 (設定で on の資料だけ。0.46.0)
  ASL.showLoop = (on) => { const b = $("toolLoop"); if (b) b.classList.toggle("on", !!on); if (ASL.flashHud) ASL.flashHud(ASL.t(on ? "loopOn" : "loopOff")); };
  // 速度を替えたら右上のボタンの文字と知らせ (asl-narr.js の ASL.setRate が呼ぶ)
  ASL.showRate = (r) => { const b = $("toolRate"); if (b) b.textContent = "×" + r; if (ASL.flashHud) ASL.flashHud(ASL.t("rate").replace("{r}", r)); };
  function navTools() {                                // 発表窓 (MATLAB) ではキーがあるので出さない。PWA は右上の ⛶ があるので全画面は出さない
    for (const id of ["toolSub", "toolNarr", "toolFs", "toolPause", "toolRate", "toolLoop"]) { const b = $(id); if (b) b.classList.toggle("off", !!S.html || (id === "toolFs" && !!$("fsBtn"))); }
    const lg = $("toolLang"); if (lg) lg.classList.toggle("off", !!S.html || !ASL.subLangChoices().length);
    const ls = $("toolList"); if (ls) ls.classList.toggle("off", !!S.html || !S.ovEnabled);
  }
  navTools();
  S.nav.coarse = !!(window.matchMedia && window.matchMedia("(pointer: coarse)").matches);
  if (S.nav.coarse) $("root").classList.add("nav-touch");
  window.addEventListener("mousemove", () => { if (performance.now() - S.nav.lastTouch > 800) navWake(); });   // タッチの後のまねのマウスの動きは数えない
  setInterval(() => {
    const root = $("root");
    root.classList.toggle("nav-quiet", !!document.querySelector(".bubble.on"));      // 吹き出しと重なることがあるので薄く
    root.classList.toggle("nav-off", !S.started || !!S.recording);
  }, 400);
  {
    const stage = $("stage");
    let tch = null;
    stage.addEventListener("touchstart", (e) => {
      S.nav.lastTouch = performance.now();
      $("root").classList.add("nav-touch"); navWake(3000);
      clearTimeout(S.nav.longT);
      if (e.touches.length !== 1) { tch = null; return; }                            // 2 本の指 (拡大) は何もしない
      const t = e.touches[0];
      tch = { x: t.clientX, y: t.clientY, moved: false, long: false };
      S.nav.longT = setTimeout(() => {
        if (tch && !tch.moved && S.started && !S.helpOn && !S.ovOn && !S.recording) { tch.long = true; pointAt(tch.x, tch.y); }
      }, 600);
    }, { passive: true });
    stage.addEventListener("touchmove", (e) => {
      if (!tch || e.touches.length !== 1) return;
      const t = e.touches[0];
      if (Math.abs(t.clientX - tch.x) > 12 || Math.abs(t.clientY - tch.y) > 12) { tch.moved = true; clearTimeout(S.nav.longT); }
    }, { passive: true });
    stage.addEventListener("touchend", (e) => {
      clearTimeout(S.nav.longT); S.nav.lastTouch = performance.now();
      if (!tch) return;
      const t = e.changedTouches[0], was = tch; tch = null;
      const dx = t.clientX - was.x, dy = t.clientY - was.y;
      if (was.long) { e.preventDefault(); return; }                                   // 長押し: ポインタだけ (まねのクリックで次へ進まない)
      if (Math.abs(dx) > 60 && Math.abs(dx) > 1.5 * Math.abs(dy)) { e.preventDefault(); navGo(dx < 0 ? +1 : -1); }   // 左へ払う = 次、右へ = 前
      // それ以外 (タップ) はブラウザのまねのクリック (mousedown) が次へ進める
    }, { passive: false });
    stage.addEventListener("touchcancel", () => { clearTimeout(S.nav.longT); tch = null; });
    // テスト用: 舞台の真ん中から dx だけ払う (hold ミリ秒押してから離す)。MATLAB の simSwipe から
    ASL.simSwipe = (dx, hold) => {
      try {
        const r = stage.getBoundingClientRect(), x = r.left + r.width / 2, y = r.top + r.height / 2;
        const mk = (cx) => new Touch({ identifier: 1, target: stage, clientX: cx, clientY: y });
        const fire = (type, cx, list) => stage.dispatchEvent(new TouchEvent(type, { touches: list ? [mk(cx)] : [], changedTouches: [mk(cx)], bubbles: true, cancelable: true }));
        fire("touchstart", x, true);
        if (dx) fire("touchmove", x + dx, true);
        if (hold) setTimeout(() => fire("touchend", x + dx, false), hold); else fire("touchend", x + dx, false);
        return true;
      } catch (err) { return false; }
    };
  }
  ASL.navProbe = () => {
    const box = (id) => { const e = $(id); if (!e) return null; const r = e.getBoundingClientRect(); return [Math.round(r.left), Math.round(r.top), Math.round(r.width)]; };
    const root = $("root");
    return { prev: box("navPrev"), next: box("navNext"), inBand: S.nav.inBand, touch: root.classList.contains("nav-touch"),
             off: root.classList.contains("nav-off"), win: [window.innerWidth, window.innerHeight] };
  };

  // Debug / test hook from MATLAB: simulate a key press inside the page
  if (!ASL._simKeyInstalled) { ASL._simKeyInstalled = true; }
  ASL.simKey = (key, shift) => window.dispatchEvent(new KeyboardEvent("keydown", { key: key, shiftKey: !!shift, bubbles: true, cancelable: true }));

  // ---------- frame loop ----------
  function frame(now) {
    const dt = Math.min(0.1, (now - S.lastT) / 1000);
    updatePointer(now);
    if (ASL.onFrame) ASL.onFrame(dt, now);
    S.lastT = now;
    requestAnimationFrame(frame);
  }
})();
