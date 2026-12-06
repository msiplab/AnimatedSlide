/* テスト用の小さなビューワー: web/viewer.js の ASL.plugins (register・beforeNext・gate・deliver) と next / goto の
   流れだけを同じ形で持つ。プラグインの page.js を読み、timeline を渡して、キー操作の代わりに next() を呼ぶ。 */
"use strict";
const path = require("path");
const { install } = require("./fakedom");
function makeViewer(tl, pluginIds, opts) {
  opts = opts || {};
  const dom = install();
  const sent = [];
  const S = { tl: null, slide: 1, step: 0, gen: 0, lang: "ja", html: null };
  const PL = { factories: [], live: [] };
  const items = (sl, id) => (sl && sl.fx && sl.fx[id]) || [];
  const ASL = (global.ASL = { state: S, flashes: [] });
  const cur = () => S.tl.slides[S.slide - 1];
  ASL.plugins = {
    register(id, factory) { PL.factories.push({ id, factory }); },
    items,
    beforeNext(leaving) { for (const p of PL.live) { if (p.h.onHold && p.h.onHold({ sl: cur(), step: S.step, leaving })) return "block"; } for (const p of PL.live) { if (p.h.onBeforeNext) { const r = p.h.onBeforeNext({ sl: cur(), step: S.step, leaving }); if (r) return r; } } return null; },
    async beforeLeave(sl) { for (const p of PL.live) { if (p.h.onBeforeLeave) { const r = await p.h.onBeforeLeave(sl); if (r) return r; } } return null; },
    gate(from, to) { for (const p of PL.live) { if (p.h.onGate) { const r = p.h.onGate(from, to); if (r) return r; } } return null; },
    reach() { let m = null; for (const p of PL.live) { if (p.h.onReach) { const r = p.h.onReach(); if (r != null && isFinite(r)) m = m == null ? +r : Math.min(m, +r); } } return m; },
    deliver(d) { for (const p of PL.live) if (p.id === d.id && p.h.onMessage) p.h.onMessage(d.name, d.data); },
    key(e) { for (const p of PL.live) if (p.h.onKey && p.h.onKey(e)) return true; return false; },
    has: (id) => PL.factories.some((f) => f.id === id)
  };
  ASL.toStage = (x, y) => [x * 1920, y * 1080];
  ASL.flashHud = (t) => ASL.flashes.push(t);
  ASL.t = (k) => k;
  ASL.send = (name, data) => sent.push({ name, data });
  function call(what, sl, step) { for (const p of PL.live) { const f = p.h[what]; if (f) what === "onStep" ? f(sl, step, items(sl, p.id)) : f(sl, items(sl, p.id)); } }
  function goto(k, step) {
    const n = S.tl.slides.length;
    k = Math.max(1, Math.min(n, k | 0));
    if (k !== S.slide) { const g = ASL.plugins.gate(S.slide, k); if (g && g !== k) { if (g === S.slide) return; k = g; step = 0; } }
    const sl = S.tl.slides[k - 1];
    step = Math.max(0, Math.min(sl.nSteps, step | 0));
    const changed = k !== S.slide || !S.started;
    S.slide = k; S.step = step; S.started = true;
    if (changed) call("onSlide", sl);
    call("onStep", sl, step);
  }
  function next() {
    const sl = cur();
    const r = ASL.plugins.beforeNext(S.step >= sl.nSteps);
    if (r === "block") return;
    if (r && r.stay) return;
    if (r && r.slide) { if (r.slide === S.slide) S.started = false; goto(r.slide, r.step || 0); return; }
    if (S.step < sl.nSteps) goto(S.slide, S.step + 1);
    else if (S.slide < S.tl.slides.length) goto(S.slide + 1, 0);
  }
  ASL.goto = goto; ASL.next = next;
  ASL.nextSlide = () => {                                     // web/viewer.js の ASL.nextSlide と同じ
    const r = ASL.plugins.beforeNext(true);
    if (r === "block" || (r && r.stay)) return;
    if (r && r.slide) { if (r.slide === S.slide) S.started = false; goto(r.slide, r.step || 0); return; }
    goto(Math.min(S.tl.slides.length, S.slide + 1), 0);
  };
  for (const id of pluginIds) require(path.join(__dirname, "..", "..", "plugins", id, "page.js"));
  async function start() {
    S.tl = tl;
    for (const f of PL.factories) PL.live.push({ id: f.id, h: f.factory({ id: f.id, send: (name, data) => sent.push({ plugin: f.id, name, data }) }) || {} });
    for (const p of PL.live) if (p.h.onTimeline) await p.h.onTimeline(tl);
    goto(1, 0);
  }
  const probe = (id) => PL.live.find((p) => p.id === id).h.probe();
  return { ASL, S, dom, sent, start, next, goto, probe, panel: () => dom.document.querySelector(".quiz-panel"),
           choose: (n) => dom.document.querySelectorAll(".quiz-choice")[n - 1].click(),
           act: () => dom.document.querySelector(".quiz-act") };
}
module.exports = { makeViewer };
