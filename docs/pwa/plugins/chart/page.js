/* Chart plugin (plugins/chart): draws the slide's chart items (timeline slides[k].fx.chart; older files: slides[k].charts)
   from asl.chartSpec ( {id, kind, x, series[{name,y}], at, build, from, show, nBuild, …})
   as SVG on the stage (no libraries). Series / points appear step by step with a short animation.
   Interactive: hover a point to see its value, click a legend entry to hide / show a series,
   [ ] keys highlight the previous / next series, or — for a chart with param/variants (@chart param= values=) —
   switch the parameter value (also ◀ ▶ and a slider above the chart). All values are precomputed, so this
   works in the browser version too; the axes are shared by all values so the curves can be compared.      */
(function () {
  "use strict";
  const ASL = window.ASL;
  const $ = (id) => document.getElementById(id);
  const NS = "http://www.w3.org/2000/svg";
  // 配色 (timeline.config.chartPalette。設定タブの「グラフの配色」)
  const PALETTES = {
    asl:   ["#2070B0", "#C05010", "#508030", "#7B3FA0", "#C09010", "#606870"],   // MSIP Lab の青・橙・緑 + 紫・黄・灰
    vivid: ["#1F77B4", "#FF7F0E", "#2CA02C", "#D62728", "#9467BD", "#17BECF"],
    gray:  ["#202020", "#606060", "#909090", "#B8B8B8", "#404040", "#787878"]
  };
  function colors() { const c = (ASL.state && ASL.state.tl && ASL.state.tl.config) || {}; return PALETTES[c.chartPalette] || PALETTES.asl; }
  const C = { charts: [], hi: -1, vi: {} };      // vi: 選んでいるパラメータの値 (グラフの id → 番号)
  ASL.charts = C;
  const items = (sl) => ASL.plugins.items(sl, "chart");   // このスライドのグラフ (timeline の slides[k].fx.chart)

  function el(tag, attrs, parent) {
    const e = document.createElementNS(NS, tag);
    for (const k of Object.keys(attrs || {})) e.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(e);
    return e;
  }
  function fmt(v) { return Math.abs(v) >= 100 ? v.toFixed(0) : (Math.abs(v) >= 10 ? v.toFixed(1) : v.toFixed(2)).replace(/\.?0+$/, ""); }
  function niceTicks(lo, hi, n) {
    if (!(hi > lo)) { hi = lo + 1; }
    const raw = (hi - lo) / n, p = Math.pow(10, Math.floor(Math.log10(raw)));
    const step = [1, 2, 2.5, 5, 10].map((m) => m * p).find((s) => s >= raw) || raw;
    const t = []; for (let v = Math.ceil(lo / step) * step; v <= hi + 1e-9; v += step) t.push(+v.toFixed(10));
    return t;
  }

  function build(spec) {
    const host = $("charts");
    const sl = ASL.state.tl ? ASL.state.tl.slides[ASL.state.slide - 1] : null;
    const cb = (sl && sl.cb) || [0, 0, 1920, 1080];
    const at = spec.at || [0.55, 0.15, 0.4, 0.6];
    const W = Math.round(cb[2] * at[2]), H = Math.round(cb[3] * at[3]);
    const box = document.createElement("div");
    box.className = "chart-box";
    box.style.cssText = "position:absolute;left:" + Math.round(cb[0] + cb[2] * at[0]) + "px;top:" + Math.round(cb[1] + cb[3] * at[1]) + "px;width:" + W + "px;height:" + H + "px;";
    host.appendChild(box);
    const svg = el("svg", { viewBox: "0 0 " + W + " " + H, width: W, height: H }, null);
    box.appendChild(svg);
    const m = { l: 86, r: 24, t: spec.title ? 46 : 22, b: spec.xlabel ? 64 : 40 };
    const pw = W - m.l - m.r, ph = H - m.t - m.b;
    const V = Array.isArray(spec.variants) && spec.variants.length ? spec.variants : null;
    const vi = V ? Math.max(0, Math.min(V.length - 1, C.vi[spec.id] != null ? C.vi[spec.id] : (spec.variant || 0))) : 0;
    const arr = (a) => Array.isArray(a) ? a : (a == null ? [] : [a]);
    const series = arr(V ? V[vi].series : spec.series).map((q) => Object.assign({}, q, { y: arr(q.y) }));   // 1 点だけの系列は y が数になる (jsonencode)
    const x = arr(V ? V[vi].x : spec.x);
    const allSeries = V ? [].concat(...V.map((v) => arr(v.series))) : series;     // 軸はすべての値で共通
    const allX = V ? [].concat(...V.map((v) => arr(v.x))) : x;
    const isBar = spec.kind === "bar";
    const n = x.length;
    let ymin = Infinity, ymax = -Infinity;
    for (const s of allSeries) for (const v of arr(s.y)) { if (v < ymin) ymin = v; if (v > ymax) ymax = v; }
    if (isBar && ymin > 0) ymin = 0;
    if (spec.ymin != null && !isNaN(spec.ymin)) ymin = spec.ymin;
    if (spec.ymax != null && !isNaN(spec.ymax)) ymax = spec.ymax;
    if (!(ymax > ymin)) { ymax = ymin + 1; }
    const yt = niceTicks(ymin, ymax, 5); ymin = Math.min(ymin, yt[0]); ymax = Math.max(ymax, yt[yt.length - 1]);
    const xmin = isBar ? -0.5 : Math.min.apply(null, allX), xmax = isBar ? n - 0.5 : Math.max.apply(null, allX);
    const X = (v) => m.l + (xmax > xmin ? (v - xmin) / (xmax - xmin) : 0.5) * pw;
    const Y = (v) => m.t + (1 - (v - ymin) / (ymax - ymin)) * ph;
    // frame / grid / axes
    el("rect", { x: 0, y: 0, width: W, height: H, rx: 14, class: "chart-bg" }, svg);
    for (const v of yt) {
      el("line", { x1: m.l, x2: m.l + pw, y1: Y(v), y2: Y(v), class: "chart-grid" }, svg);
      el("text", { x: m.l - 10, y: Y(v) + 7, class: "chart-tick", "text-anchor": "end" }, svg).textContent = fmt(v);
    }
    const labels = (series[0] && series[0].labels) ? arr(series[0].labels) : null;   // 1 本だけのバーは文字列になる
    const xt = isBar ? x.map((_, i) => i) : niceTicks(xmin, xmax, 6);
    for (let i = 0; i < xt.length; i++) {
      const v = xt[i];
      if (!isBar) el("line", { x1: X(v), x2: X(v), y1: m.t, y2: m.t + ph, class: "chart-grid" }, svg);
      el("text", { x: X(v), y: m.t + ph + 26, class: "chart-tick", "text-anchor": "middle" }, svg).textContent = isBar ? (labels ? labels[i] : fmt(x[i])) : fmt(v);
    }
    el("line", { x1: m.l, x2: m.l + pw, y1: m.t + ph, y2: m.t + ph, class: "chart-axis" }, svg);
    el("line", { x1: m.l, x2: m.l, y1: m.t, y2: m.t + ph, class: "chart-axis" }, svg);
    if (spec.title) el("text", { x: W / 2, y: 30, class: "chart-title", "text-anchor": "middle" }, svg).textContent = spec.title;
    if (spec.xlabel) el("text", { x: m.l + pw / 2, y: H - 14, class: "chart-label", "text-anchor": "middle" }, svg).textContent = spec.xlabel;
    if (spec.ylabel) el("text", { x: 20, y: m.t + ph / 2, class: "chart-label", "text-anchor": "middle", transform: "rotate(-90 20 " + (m.t + ph / 2) + ")" }, svg).textContent = spec.ylabel;
    // series
    const tip = document.createElement("div"); tip.className = "chart-tip"; box.appendChild(tip);
    const groups = [];
    const bw = isBar ? (pw / Math.max(1, n)) * 0.72 / Math.max(1, series.length) : 0;
    series.forEach((s, si) => {
      const COLORS = colors(); const col = COLORS[si % COLORS.length];
      const g = el("g", { class: "chart-series", "data-i": si }, svg);
      const items = [];
      if (isBar) {
        for (let i = 0; i < n; i++) {
          const x0 = X(i) - (series.length * bw) / 2 + si * bw;
          const r = el("rect", { x: x0, y: Y(Math.max(0, Math.min(ymax, s.y[i]))), width: bw - 3, height: Math.max(0, Y(Math.max(ymin, 0)) - Y(Math.min(ymax, Math.max(0, s.y[i])))), fill: col, class: "chart-bar", rx: 3 }, g);
          r.style.transformOrigin = "0 " + Y(Math.max(ymin, 0)) + "px";
          attachTip(r, (labels ? labels[i] : fmt(x[i])) + " : " + s.name + " = " + fmt(s.y[i]));
          items.push(r);
        }
      } else {
        if (spec.kind === "line") {
          let d = ""; for (let i = 0; i < n; i++) d += (i ? " L " : "M ") + X(x[i]).toFixed(1) + " " + Y(s.y[i]).toFixed(1);
          const p = el("path", { d: d, fill: "none", stroke: col, "stroke-width": 5, "stroke-linejoin": "round", "stroke-linecap": "round", class: "chart-line" }, g);
          const len = p.getTotalLength ? p.getTotalLength() : 2000;
          p.style.strokeDasharray = len; p.style.strokeDashoffset = len; p.dataset.len = len;
          items.push(p);
        }
        for (let i = 0; i < n; i++) {
          const c = el("circle", { cx: X(x[i]), cy: Y(s.y[i]), r: 8, fill: col, stroke: "#fff", "stroke-width": 2, class: "chart-pt" }, g);
          attachTip(c, s.name + " : " + (spec.xlabel || "x") + " = " + fmt(x[i]) + ", " + fmt(s.y[i]));
          items.push(c);
        }
      }
      groups.push({ g: g, items: items, name: s.name, color: col, on: true });
    });
    // legend (click toggles the series)
    const lg = el("g", { class: "chart-legend" }, svg);
    groups.forEach((gr, si) => {
      const y0 = m.t + 10 + si * 30;
      const r = el("rect", { x: m.l + pw - 230, y: y0 - 12, width: 220, height: 26, rx: 6, class: "chart-legend-item" }, lg);
      el("rect", { x: m.l + pw - 220, y: y0 - 6, width: 26, height: 14, fill: gr.color, rx: 3 }, lg);
      el("text", { x: m.l + pw - 186, y: y0 + 6, class: "chart-legend-text" }, lg).textContent = gr.name;
      r.style.pointerEvents = "auto";
      r.addEventListener("click", (e) => { e.stopPropagation(); gr.on = !gr.on; gr.g.style.opacity = gr.on ? "" : "0.15"; });
      r.addEventListener("mousedown", (e) => e.stopPropagation());
    });
    function attachTip(node, text) {
      node.style.pointerEvents = "auto";
      node.addEventListener("mouseenter", (ev) => { tip.textContent = text; tip.style.display = "block"; const bb = node.getBoundingClientRect(), bx = box.getBoundingClientRect(); const sc = ASL.state.scale || 1; tip.style.left = ((bb.left + bb.width / 2 - bx.left) / sc) + "px"; tip.style.top = ((bb.top - bx.top) / sc - 14) + "px"; });
      node.addEventListener("mouseleave", () => { tip.style.display = "none"; });
    }
    if (V) paramControl(box, spec, V, vi);
    return { spec: spec, box: box, groups: groups, n: n };
  }

  // パラメータの切り替え (グラフの上): ◀ 名前 = 値 ▶ とスライダー。押してもスライドは進まない
  function paramControl(box, spec, V, vi) {
    const pc = document.createElement("div"); pc.className = "chart-param";
    const mk = (tag, cls, txt) => { const e = document.createElement(tag); if (cls) e.className = cls; if (txt != null) e.textContent = txt; pc.appendChild(e); return e; };
    const prev = mk("button", "", "◀");
    const lab = mk("span", "chart-param-value", (spec.paramLabel || spec.param) + " = " + V[vi].value);
    const next = mk("button", "", "▶");
    const rng = mk("input"); rng.type = "range"; rng.min = 0; rng.max = V.length - 1; rng.step = 1; rng.value = vi;
    prev.disabled = vi === 0; next.disabled = vi === V.length - 1;
    prev.addEventListener("click", () => setVariant(spec.id, vi - 1));
    next.addEventListener("click", () => setVariant(spec.id, vi + 1));
    // ドラッグ中は値の表示だけ変え、離したら描き直す (描き直すとスライダーも作り直されてドラッグが切れるため)
    rng.addEventListener("input", () => { lab.textContent = (spec.paramLabel || spec.param) + " = " + V[+rng.value].value; });
    rng.addEventListener("change", () => setVariant(spec.id, +rng.value));
    for (const ev of ["mousedown", "click", "wheel", "contextmenu"]) pc.addEventListener(ev, (e) => e.stopPropagation());
    pc.style.pointerEvents = "auto";
    box.appendChild(pc);
  }
  function setVariant(id, i) {
    const sl = ASL.state.tl ? ASL.state.tl.slides[ASL.state.slide - 1] : null; if (!sl) return;
    const spec = items(sl).find((c) => c.id === id); if (!spec || !spec.variants) return;
    const n = spec.variants.length; i = Math.max(0, Math.min(n - 1, i));
    if (C.vi[id] === i) return;
    C.vi[id] = i;
    ASL.onSlideCharts(sl);
    ASL.send("chartParam", { id: id, param: spec.param, value: spec.variants[i].value, slide: ASL.state.slide });
  }
  ASL.setChartVariant = setVariant;

  function applyStep(ch, step) {
    const sp = ch.spec;
    const shown = step >= (sp.show || 0);
    ch.box.style.opacity = shown ? "1" : "0";
    ch.box.style.visibility = shown ? "" : "hidden";                   // 出す前の凡例や点がクリックやツールチップを受けないように
    const pc = ch.box.querySelector(".chart-param"); if (pc) pc.style.pointerEvents = step >= (sp.show || 0) ? "auto" : "none";
    ch.groups.forEach((gr, si) => {
      let visibleSeries = true, visiblePts = ch.n;
      if (sp.build === "series") visibleSeries = step >= (sp.from || 1) + si;
      else if (sp.build === "points") visiblePts = Math.max(0, Math.min(ch.n, step - (sp.from || 1) + 1));
      gr.g.style.visibility = visibleSeries ? "visible" : "hidden";
      let pi = 0;
      for (const it of gr.items) {
        if (it.classList.contains("chart-line")) {
          const len = +it.dataset.len;
          it.style.strokeDashoffset = visibleSeries ? (sp.build === "points" ? len * (1 - visiblePts / Math.max(1, ch.n)) : 0) : len;
        } else {
          const show = visibleSeries && pi < visiblePts; pi++;
          it.style.opacity = show ? "1" : "0";
          it.style.transform = show ? "scale(1)" : "scale(0.01)";
        }
      }
    });
  }

  ASL.onSlideCharts = function (sl) {
    $("charts").innerHTML = ""; C.charts = []; C.hi = -1;
    for (const spec of items(sl)) { try { C.charts.push(build(spec)); } catch (e) { ASL.send("error", { where: "chart", id: spec.id, message: String(e) }); } }
    for (const ch of C.charts) applyStep(ch, ASL.state.step);
  };
  ASL.onStepCharts = function (sl, step) { for (const ch of C.charts) applyStep(ch, step); };
  // [ ] : パラメータのあるグラフなら値を変える。無ければ系列を 1 つずつ強調 (ほかは薄く)
  ASL.chartParam = function (dir) {
    const pv = C.charts.find((c) => Array.isArray(c.spec.variants) && c.spec.variants.length);
    if (pv) { const id = pv.spec.id, cur = C.vi[id] != null ? C.vi[id] : (pv.spec.variant || 0); setVariant(id, cur + dir); return; }
    const ch = C.charts[0]; if (!ch) return;
    const n = ch.groups.length; C.hi = ((C.hi + dir) % (n + 1) + (n + 1)) % (n + 1) - 0; // -1..n-1 cycle via n+1 states
    const idx = C.hi === n ? -1 : C.hi;
    ch.groups.forEach((gr, i) => { gr.g.style.opacity = (idx < 0 || i === idx) ? (gr.on ? "" : "0.15") : "0.18"; });
  };
  // プラグインとして登録 (viewer.js がキャラクター・ナレーションの後に呼ぶ)
  ASL.plugins.register("chart", () => ({
    onTimeline: () => { C.vi = {}; C.hi = -1; },                       // 別の資料のパラメータの選び方を引きずらない
    onSlide: (sl) => ASL.onSlideCharts(sl),
    onStep: (sl, step) => ASL.onStepCharts(sl, step),
    probe: () => ({ n: C.charts.length, svg: $("charts").querySelectorAll("svg").length,
                    lines: [...$("charts").querySelectorAll(".chart-line")].filter((e) => parseFloat(e.style.strokeDashoffset) === 0).length,
                    points: [...$("charts").querySelectorAll(".chart-pt")].filter((e) => e.style.opacity === "1").length })
  }));
  // MATLAB "chart" event: {id, x, series} replaces the data of a chart on the current slide (live update)
  ASL.onChart = function (d) {
    const sl = ASL.state.tl ? ASL.state.tl.slides[ASL.state.slide - 1] : null; if (!sl || !d || !d.id) return;
    const list = items(sl), i = list.findIndex((c) => c.id === d.id); if (i < 0) return;
    list[i] = Object.assign({}, list[i], d);
    ASL.onSlideCharts(sl);
  };
})();
