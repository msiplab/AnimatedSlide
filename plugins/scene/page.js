/* Scene plugin (plugins/scene): @bg = color / image / video behind the slide (visible outside the slide's box:
   letterbox bars, or the margin when the slide is shrunk), with a camera move (pan / tilt / roll / zoom) by the
   Web Animations API; @fg = image or text above the slide and below the characters (from= step).
   Items: timeline slides[k].fx.scene (aslScenePlugin). Defaults: config.sceneBg* / sceneMotion* (settings tab).
   G toggles the motion (and the video) on / off.                                                              */
(function () {
  "use strict";
  const ASL = window.ASL;
  const $ = (id) => document.getElementById(id);
  const Z = { conf: {}, key: "", anim: null, paused: false, layer: null, video: null, fg: [] };
  const PRESET = {                                     // 片道の始めと終わり (x, y = 舞台の割合、roll = 度)
    "pan-left":  ["x=0.08", "x=-0.08"], "pan-right": ["x=-0.08", "x=0.08"],
    "tilt-up":   ["y=0.08", "y=-0.08"], "tilt-down": ["y=-0.08", "y=0.08"],
    "zoom-in":   ["zoom=1", "zoom=1.25"], "zoom-out": ["zoom=1.25", "zoom=1"],
    "drift":     ["x=0.03 zoom=1 roll=-2", "x=-0.03 y=0.02 zoom=1.2 roll=2"]
  };
  const color = (c) => { c = String(c || "").trim(); return /^[0-9a-fA-F]{3}([0-9a-fA-F]{3})?$/.test(c) ? "#" + c : c; };   // tex では # を書きにくいので無くてもよい
  function pose(s) {
    const p = { x: 0, y: 0, zoom: 1, roll: 0 };
    for (const t of String(s || "").split(/[\s,]+/)) { const m = /^(x|y|zoom|roll)=(-?[\d.]+)$/.exec(t); if (m) p[m[1]] = +m[2]; }
    return "translate(" + (p.x * 100) + "%, " + (p.y * 100) + "%) scale(" + p.zoom + ") rotate(" + p.roll + "deg)";
  }
  function setup() {
    const st = $("stage"), sl = $("slide");
    if (!$("sceneBg")) { const b = document.createElement("div"); b.id = "sceneBg"; st.insertBefore(b, st.firstChild); }
    if (!$("sceneFg")) { const f = document.createElement("div"); f.id = "sceneFg"; st.insertBefore(f, sl.nextSibling); }
  }
  // このスライドの背景 (@bg が無ければ設定の値)
  function bgSpec(items) {
    const c = Z.conf, b = items.filter((i) => i.kind === "bg").pop() || {};
    if (b.none) return { color: "#000" };
    const s = {
      color: color(b.color || c.sceneBgColor || "#000"),
      image: b.image || (!b.video && c.sceneBgKind === "image" ? c.sceneBgFile : ""),
      video: b.video || (!b.image && c.sceneBgKind === "video" ? c.sceneBgFile : ""),
      fit: b.fit || c.sceneBgFit || "cover",
      blur: +(b.blur != null ? b.blur : (c.sceneBgBlur || 0)), dim: +(b.dim != null ? b.dim : (c.sceneBgDim || 0)),
      motion: b.motion || (b.from || b.to ? "custom" : (c.sceneMotion || "none")),
      from: b.from, to: b.to, dur: +(b.dur || c.sceneMotionSec || 20), loop: b.loop || "alternate"
    };
    if (b.color && !b.image && !b.video) { s.image = ""; s.video = ""; }   // 色だけの @bg は設定の画像を使わない
    return s;
  }
  function applyBg(s) {
    const host = $("sceneBg");
    const key = JSON.stringify(s);
    if (key === Z.key) return;                        // 前のスライドと同じなら、そのまま (動画・カメラワークを始めからにしない)
    Z.key = key;
    if (Z.anim) { Z.anim.cancel(); Z.anim = null; }
    host.innerHTML = ""; Z.layer = null; Z.video = null;
    host.style.background = s.color;
    const moving = s.motion && s.motion !== "none" && (s.image || s.video);
    let el = null;
    if (s.video) {
      el = document.createElement("video");
      Object.assign(el, { muted: true, loop: true, autoplay: true, playsInline: true });
      el.setAttribute("muted", ""); el.src = ASL.res(s.video);
      el.style.objectFit = s.fit === "contain" ? "contain" : "cover";
      el.play().catch(() => {});
      Z.video = el;
    } else if (s.image) {
      el = document.createElement("div");
      el.style.backgroundImage = "url(\"" + ASL.res(s.image) + "\")";
      el.style.backgroundSize = s.fit === "tile" ? "auto" : s.fit;
      el.style.backgroundRepeat = s.fit === "tile" ? "repeat" : "no-repeat";
    }
    if (el) {
      el.className = "scene-layer" + (moving ? " moving" : "");
      if (s.blur > 0) el.style.filter = "blur(" + s.blur + "px)";
      host.appendChild(el); Z.layer = el;
      if (moving) {
        const pr = PRESET[s.motion] || [s.from || "", s.to || s.from || ""];
        Z.anim = el.animate([{ transform: pose(pr[0]) }, { transform: pose(pr[1]) }],
          { duration: Math.max(1, s.dur) * 1000, iterations: s.loop === "once" ? 1 : Infinity,
            direction: s.loop === "loop" ? "normal" : "alternate", easing: "ease-in-out", fill: "both" });
        if (Z.paused) Z.anim.pause();
      }
    }
    if (s.dim > 0) { const d = document.createElement("div"); d.className = "scene-dim"; d.style.opacity = Math.min(1, s.dim); host.appendChild(d); }
    if (Z.video && Z.paused) Z.video.pause();
  }
  // 前景 (@fg): image / text、at = x,y[,w,h] (スライドの割合)、from = 出す段階
  function applyFg(items) {
    const host = $("sceneFg"); host.innerHTML = ""; Z.fg = [];
    for (const f of items.filter((i) => i.kind === "fg")) {
      const at = String(f.at || (f.image ? "0,0,1,1" : "0.5,0.5")).split(/[\s,]+/).map(Number);
      const [x0, y0] = ASL.toStage(at[0], at[1]);
      let el;
      if (f.image) {
        el = document.createElement("img"); el.src = ASL.res(f.image); el.className = "scene-fg";
        const [x1, y1] = ASL.toStage(at[0] + (at[2] || 1), at[1] + (at[3] || 1));
        Object.assign(el.style, { left: x0 + "px", top: y0 + "px", width: (x1 - x0) + "px", height: (y1 - y0) + "px" });
      } else if (f.text != null) {
        el = document.createElement("div"); el.className = "scene-fg text"; el.textContent = String(f.text).replace(/\\n/g, "\n");
        Object.assign(el.style, { left: x0 + "px", top: y0 + "px", fontSize: (+(f.size || 48)) + "px" });
        if (f.color) el.style.color = color(f.color);
      } else continue;
      if (f.opacity != null) el.dataset.op = f.opacity;
      el.dataset.from = +(f.from || 0);
      host.appendChild(el); Z.fg.push(el);
    }
  }
  function fgStep(step) { for (const el of Z.fg) el.style.opacity = step >= +el.dataset.from ? (el.dataset.op || 1) : 0; }
  function toggle() {
    Z.paused = !Z.paused;
    if (Z.anim) Z.paused ? Z.anim.pause() : Z.anim.play();
    if (Z.video) Z.paused ? Z.video.pause() : Z.video.play().catch(() => {});
  }
  ASL.toggleSceneMotion = toggle;

  ASL.plugins.register("scene", () => ({
    onTimeline: (tl) => { Z.conf = tl.config || {}; Z.key = ""; Z.paused = false; setup(); },
    onSlide: (sl, items) => { setup(); applyBg(bgSpec(items)); applyFg(items); fgStep(ASL.state.step || 0); },
    onStep: (sl, step) => fgStep(step),
    onKey: (e) => { if (e.key === "g" || e.key === "G") { toggle(); return true; } return false; },
    probe: () => ({ bg: Z.video ? "video" : (Z.layer ? "image" : "color"), color: $("sceneBg") ? $("sceneBg").style.background : "",
                    moving: !!(Z.anim && Z.anim.playState === "running"), paused: Z.paused,
                    videoPlaying: !!(Z.video && !Z.video.paused), fg: Z.fg.length, fgShown: Z.fg.filter((e) => +e.style.opacity > 0).length })
  }));
})();
