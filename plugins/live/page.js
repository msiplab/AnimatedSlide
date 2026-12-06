/* Live plugin (plugins/live, built-in): shows the pictures drawn by MATLAB-code plugins (user plugins with
   "type": "matlab", asl.LivePlugin). Items: timeline slides[k].fx.live = [{plugin, key, image, at}] (the picture made
   at export = what the browser / PWA shows). While presenting in MATLAB, the MATLAB event "live"
   {op: "show", key, src, at} / {op: "clear", key} replaces or removes a picture (asl.LiveApi).               */
(function () {
  "use strict";
  const ASL = window.ASL;
  const $ = (id) => document.getElementById(id);
  const L = { els: {}, sl: null };
  const NOTE = { ja: "MATLAB で発表すると、ここが発表中に変わります", en: "Updates live when presented in MATLAB" };
  function host() {
    let h = $("live");
    if (!h) {
      h = document.createElement("div"); h.id = "live";
      $("stage").insertBefore(h, $("chars"));          // スライドの上・キャラクターの下 (前景と同じ層)
    }
    return h;
  }
  function place(el, at) {
    const a = (Array.isArray(at) ? at : String(at || "0.55,0.15,0.4,0.6").split(/[\s,]+/)).map(Number);
    const [x0, y0] = ASL.toStage(a[0], a[1]), [x1, y1] = ASL.toStage(a[0] + (a[2] || 0.4), a[1] + (a[3] || 0.6));
    Object.assign(el.style, { left: x0 + "px", top: y0 + "px", width: (x1 - x0) + "px", height: (y1 - y0) + "px" });
  }
  function show(key, src, at) {
    let el = L.els[key];
    if (!el) { el = document.createElement("img"); el.className = "live-img"; host().appendChild(el); L.els[key] = el; }
    if (at != null || !el.dataset.at) el.dataset.at = JSON.stringify(at != null ? at : null);
    place(el, JSON.parse(el.dataset.at || "null"));
    el.src = ASL.res(src);
  }
  function clearAll() { host().innerHTML = ""; L.els = {}; }
  const one = (x) => (Array.isArray(x) ? x[0] : x);   // MATLAB の string は 1 要素の配列で届くことがある
  ASL.onLive = function (d0) {                         // MATLAB から (asl.LiveApi)
    if (!d0) return;
    const d = { op: one(d0.op), key: one(d0.key), src: one(d0.src), at: d0.at, slide: d0.slide };
    if (d.slide != null && ASL.state && d.slide !== ASL.state.slide) return;   // 前の枚のために描いた絵が遅れて届いたら捨てる
    L.last = { op: d.op, key: d.key, src: d.src };
    if (d.op === "clear") { const el = L.els[d.key]; if (el) { el.remove(); delete L.els[d.key]; } return; }
    if (d.op === "show" && d.src) {
      const it = (ASL.plugins.items(L.sl, "live") || []).find((x) => x.key === d.key);
      show(d.key, d.src, d.at != null ? d.at : (it ? it.at : null));
    }
  };
  ASL.plugins.register("live", () => ({
    onSlide: (sl, items) => {
      L.sl = sl; clearAll();
      for (const it of items || []) {
        if (!it.image) continue;
        show(it.key, it.image, it.at);
        if (!ASL.state.html) {                          // ブラウザ版・PWA: 応答は動かないことを書いておく
          const n = document.createElement("div"); n.className = "live-note";
          n.textContent = NOTE[ASL.state.lang] || NOTE.ja;
          const a = L.els[it.key];
          n.style.left = a.style.left; n.style.top = (parseFloat(a.style.top) - 30) + "px";
          host().appendChild(n);
        }
      }
    },
    probe: () => ({ n: Object.keys(L.els).length, srcs: Object.values(L.els).map((e) => e.getAttribute("src") || ""), last: L.last || null })
  }));
})();
