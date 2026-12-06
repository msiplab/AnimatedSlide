/* Drawing pad for AnimatedSlide characters. Runs in MATLAB uihtml (asl.DrawTool) or standalone.
   Each part (layer/variant) is its own 600x800 canvas. Save sends PNG data URLs to MATLAB,
   which writes characters/<id>/parts/*.png + character.json (asl.writeCharacter).           */
(function () {
  "use strict";
  const ASL = window.ASL;
  const W = 600, H = 800;
  const $ = (id) => document.getElementById(id);

  // ---- parts: key "layer" or "layer/variant"; label; tip for the guide ----
  const GROUPS = [
    { layer: "body",  ja: "からだ", variants: null, tip: "首から下。足元は下のほう (y≈790) に" },
    { layer: "head",  ja: "あたま", variants: null, tip: "顔の土台 (目・口は別の部品に描く)。円のガイドの中に" },
    { layer: "eyes",  ja: "目",     variants: ["open", "closed", "happy"], tip: "open = ふつう、closed = まばたき (線だけ)、happy = にっこり" },
    { layer: "mouth", ja: "口",     variants: ["closed", "half", "open", "smile"], tip: "closed → half → open で口パク。smile は笑顔" },
    { layer: "brows", ja: "まゆ",   variants: ["neutral", "up", "down"], tip: "up = 驚き・喜び、down = 考え中・困り顔" },
    { layer: "armL",  ja: "左うで", variants: ["down", "wave"], tip: "down = 下ろした手、wave = 上げた手 (肩 ● を軸に振ります)" },
    { layer: "armR",  ja: "右うで", variants: ["down", "point"], tip: "point = 指さす手。右上 45° の向きに描くと、指す先に合わせて回ります" },
    { layer: "extra", ja: "おまけ", variants: ["sweat", "note"], tip: "sweat = 汗マーク、note = 考え中の印 (頭のそば)" }
  ];
  const JA = { open: "ふつう", closed: "とじる", happy: "にっこり", half: "半開き", smile: "笑顔", neutral: "ふつう", up: "上げ", down: "下げ", wave: "上げる", point: "指さす", sweat: "汗", note: "メモ" };
  const BASE = { eyes: "open", mouth: "closed", brows: "neutral", armL: "down", armR: "down", extra: "none" };

  window.addEventListener("error", (e) => { try { if (S.html) S.html.sendEventToMATLAB("jserror", { message: String(e.message), line: e.lineno }); } catch (x) { /* ignore */ } });
  const S = { html: null, cv: {}, undo: {}, redo: {}, cur: "body", tool: "pen", color: "#222222", width: 8, drawing: false, last: null, char: null, pkg: null, dirty: new Set() };
  const COLORS = ["#222222", "#ffffff", "#f4c7a1", "#ffd9b8", "#8b5a2b", "#e53935", "#fb8c00", "#fdd835", "#43a047", "#1e88e5", "#8e24aa", "#ec407a", "#9e9e9e", "#008855", "#5d4037"];

  function keyOf(layer, variant) { return variant ? layer + "/" + variant : layer; }
  function allKeys() {
    const ks = [];
    for (const g of GROUPS) { if (g.variants) for (const v of g.variants) ks.push(keyOf(g.layer, v)); else ks.push(g.layer); }
    return ks;
  }
  function getCanvas(key) {
    if (!S.cv[key]) { const c = document.createElement("canvas"); c.width = W; c.height = H; S.cv[key] = c; S.undo[key] = []; S.redo[key] = []; }
    return S.cv[key];
  }
  function hasInk(key) {
    const c = S.cv[key]; if (!c) return false;
    const d = c.getContext("2d").getImageData(0, 0, W, H).data;
    for (let i = 3; i < d.length; i += 4 * 97) if (d[i] > 8) return true;   // sparse sample
    return false;
  }

  // ---- MATLAB bridge ----
  function send(name, data) { try { if (S.html) S.html.sendEventToMATLAB(name, data || {}); } catch (e) { /* standalone */ } }
  function status(t) { $("status").textContent = t; }
  window.setup = function (h) {
    S.html = h;
    h.addEventListener("logo", (e) => { const u = (e.Data || {}).url; if (u) $("logo").src = u; });
    h.addEventListener("load", (e) => loadPackage(e.Data || {}));
    h.addEventListener("image", (e) => importImage(e.Data || {}));
    h.addEventListener("saved", (e) => { status("保存しました: " + ((e.Data || {}).folder || "")); S.dirty.clear(); });
    h.addEventListener("error", (e) => status("エラー: " + ((e.Data || {}).message || "")));
    // test hooks (asl.DrawTool のテスト用): 四角を描く / 保存する
    h.addEventListener("simDraw", (e) => {
      const d = e.Data || {}; let key = d.key || S.cur; if (Array.isArray(key)) key = key[0]; key = String(key);   // MATLAB の string は配列で届くことがある
      const c = getCanvas(key).getContext("2d"); c.fillStyle = d.color || "#222"; const r = d.rect || [200, 200, 200, 200]; c.fillRect(r[0], r[1], r[2], r[3]); select(key); afterStroke();
    });
    h.addEventListener("simSave", () => save());
    send("ready", {});
  };

  // ---- board size (canvases are absolutely positioned, so #board needs an explicit size: fit 3:4 into #center) ----
  function fitBoard() {
    const c = $("center"), b = $("board"), hint = $("hint");
    const availW = Math.max(120, c.clientWidth - 16), availH = Math.max(160, c.clientHeight - 16 - hint.offsetHeight - 6);
    const w = Math.min(availW, availH * W / H);
    b.style.width = w + "px"; b.style.height = (w * H / W) + "px";
  }
  window.addEventListener("resize", fitBoard);

  // ---- guide ----
  function drawGuide() {
    const g = $("guideCv").getContext("2d");
    g.clearRect(0, 0, W, H);
    if (!$("guide").checked) return;
    g.save(); g.strokeStyle = "rgba(0,136,85,0.55)"; g.fillStyle = "rgba(0,136,85,0.08)"; g.lineWidth = 2; g.setLineDash([8, 6]);
    // head circle
    g.beginPath(); g.arc(300, 290, 150, 0, Math.PI * 2); g.fill(); g.stroke();
    // body
    g.beginPath(); g.moveTo(215, 445); g.lineTo(385, 445); g.lineTo(420, 790); g.lineTo(180, 790); g.closePath(); g.fill(); g.stroke();
    // arms
    g.beginPath(); g.moveTo(205, 450); g.lineTo(150, 640); g.stroke();
    g.beginPath(); g.moveTo(395, 450); g.lineTo(450, 640); g.stroke();
    // pivots
    g.setLineDash([]); g.fillStyle = "rgba(229,57,53,0.8)";
    for (const [x, y] of [[300, 420], [205, 450], [395, 450]]) { g.beginPath(); g.arc(x, y, 6, 0, Math.PI * 2); g.fill(); }
    // eyes / mouth hint
    g.strokeStyle = "rgba(0,136,85,0.35)"; g.setLineDash([3, 5]);
    g.beginPath(); g.ellipse(250, 280, 28, 20, 0, 0, Math.PI * 2); g.stroke();
    g.beginPath(); g.ellipse(350, 280, 28, 20, 0, 0, Math.PI * 2); g.stroke();
    g.beginPath(); g.ellipse(300, 360, 30, 14, 0, 0, Math.PI * 2); g.stroke();
    g.fillStyle = "rgba(0,136,85,0.7)"; g.font = "16px sans-serif"; g.setLineDash([]);
    g.fillText("あたま", 265, 150); g.fillText("からだ", 265, 620); g.fillText("● 首・肩の軸", 420, 428);
    g.fillText("足元 (790)", 440, 782);
    g.restore();
  }
  function drawOnion() {
    const o = $("onionCv").getContext("2d");
    o.clearRect(0, 0, W, H);
    if (!$("onion").checked) return;
    o.save(); o.globalAlpha = 0.28;
    const [curLayer, curVar] = S.cur.split("/");
    for (const g of GROUPS) {
      if (g.layer === curLayer) {
        // other variants of the same layer are not shown; show base of other layers only
        continue;
      }
      const key = g.variants ? keyOf(g.layer, BASE[g.layer] === "none" ? g.variants[0] : (BASE[g.layer] || g.variants[0])) : g.layer;
      if (g.layer === "extra") continue;
      if (S.cv[key]) o.drawImage(S.cv[key], 0, 0);
    }
    o.restore();
  }
  function showCurrent() {
    const d = $("drawCv").getContext("2d");
    d.clearRect(0, 0, W, H);
    d.drawImage(getCanvas(S.cur), 0, 0);
    const [layer, variant] = S.cur.split("/");
    const g = GROUPS.find((x) => x.layer === layer);
    $("curName").textContent = layer + (variant ? "." + variant : "") + " (" + g.ja + (variant ? "・" + (JA[variant] || variant) : "") + ")";
    $("curTip").textContent = g.tip;
    drawOnion();
    refreshLayerButtons();
  }

  // ---- layer list ----
  function buildLayers() {
    const host = $("layers"); host.innerHTML = "";
    for (const g of GROUPS) {
      const row = document.createElement("div"); row.className = "lgrp";
      const n = document.createElement("span"); n.className = "ln"; n.textContent = g.ja; row.appendChild(n);
      const vs = g.variants || [null];
      for (const v of vs) {
        const b = document.createElement("span"); b.className = "lv"; b.dataset.key = keyOf(g.layer, v);
        b.textContent = v ? (JA[v] || v) : g.layer;
        b.addEventListener("click", () => select(b.dataset.key));
        row.appendChild(b);
      }
      host.appendChild(row);
    }
    refreshLayerButtons();
  }
  function refreshLayerButtons() {
    for (const b of document.querySelectorAll(".lv")) {
      b.classList.toggle("on", b.dataset.key === S.cur);
      const has = hasInk(b.dataset.key);
      b.classList.toggle("has", has);
      b.textContent = (has ? "✓ " : "") + (b.dataset.key.includes("/") ? (JA[b.dataset.key.split("/")[1]] || b.dataset.key.split("/")[1]) : b.dataset.key);
    }
  }
  function select(key) { S.cur = key; showCurrent(); }

  // ---- drawing ----
  function pos(e) {
    const r = $("drawCv").getBoundingClientRect();
    return { x: (e.clientX - r.left) * W / r.width, y: (e.clientY - r.top) * H / r.height, p: e.pressure && e.pressure > 0 ? e.pressure : 0.5 };
  }
  function pushUndo(key) {
    const c = getCanvas(key);
    const st = S.undo[key]; st.push(c.getContext("2d").getImageData(0, 0, W, H)); if (st.length > 30) st.shift();
    S.redo[key] = [];
  }
  function strokeTo(a, b) {
    const ctx = getCanvas(S.cur).getContext("2d");
    ctx.save();
    ctx.lineCap = "round"; ctx.lineJoin = "round";
    if (S.tool === "eraser") { ctx.globalCompositeOperation = "destination-out"; ctx.strokeStyle = "rgba(0,0,0,1)"; }
    else ctx.strokeStyle = S.color;
    const w = S.width * (0.6 + 0.8 * b.p);
    ctx.lineWidth = w;
    ctx.beginPath(); ctx.moveTo(a.x, a.y);
    const mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2;
    ctx.quadraticCurveTo(a.x, a.y, mx, my); ctx.lineTo(b.x, b.y); ctx.stroke();
    ctx.restore();
  }
  function dot(a) {
    const ctx = getCanvas(S.cur).getContext("2d");
    ctx.save();
    if (S.tool === "eraser") ctx.globalCompositeOperation = "destination-out";
    ctx.fillStyle = S.color; ctx.beginPath(); ctx.arc(a.x, a.y, S.width * (0.6 + 0.8 * a.p) / 2, 0, Math.PI * 2); ctx.fill();
    ctx.restore();
  }
  function floodFill(x, y) {
    const c = getCanvas(S.cur), ctx = c.getContext("2d");
    const img = ctx.getImageData(0, 0, W, H), d = img.data;
    x = Math.floor(x); y = Math.floor(y);
    const i0 = (y * W + x) * 4;
    const target = [d[i0], d[i0 + 1], d[i0 + 2], d[i0 + 3]];
    const col = hexToRgb(S.color);
    const tol = 40;
    const match = (i) => Math.abs(d[i] - target[0]) <= tol && Math.abs(d[i + 1] - target[1]) <= tol && Math.abs(d[i + 2] - target[2]) <= tol && Math.abs(d[i + 3] - target[3]) <= tol;
    if (match(i0) && target[3] > 200 && Math.abs(target[0] - col[0]) + Math.abs(target[1] - col[1]) + Math.abs(target[2] - col[2]) < 6) return;
    const seen = new Uint8Array(W * H);
    const stack = [[x, y]];
    while (stack.length) {
      const [px, py] = stack.pop();
      if (px < 0 || py < 0 || px >= W || py >= H) continue;
      const k = py * W + px; if (seen[k]) continue;
      const i = k * 4; if (!match(i)) continue;
      // scan line
      let xl = px, xr = px;
      while (xl - 1 >= 0 && !seen[k - (px - xl) - 1] && match((py * W + xl - 1) * 4)) xl--;
      while (xr + 1 < W && !seen[k + (xr - px) + 1] && match((py * W + xr + 1) * 4)) xr++;
      for (let xx = xl; xx <= xr; xx++) {
        const kk = py * W + xx, ii = kk * 4; seen[kk] = 1;
        d[ii] = col[0]; d[ii + 1] = col[1]; d[ii + 2] = col[2]; d[ii + 3] = 255;
        if (py > 0 && !seen[kk - W]) stack.push([xx, py - 1]);
        if (py < H - 1 && !seen[kk + W]) stack.push([xx, py + 1]);
      }
    }
    ctx.putImageData(img, 0, 0);
  }
  function hexToRgb(h) { const n = parseInt(h.slice(1), 16); return [(n >> 16) & 255, (n >> 8) & 255, n & 255]; }

  const dc = $("drawCv");
  dc.addEventListener("pointerdown", (e) => {
    if (e.button !== 0) return;
    dc.setPointerCapture(e.pointerId);
    pushUndo(S.cur);
    const p = pos(e);
    if (S.tool === "fill") { floodFill(p.x, p.y); afterStroke(); return; }
    S.drawing = true; S.last = p; dot(p); showCurrent();
  });
  dc.addEventListener("pointermove", (e) => {
    const p = pos(e);
    drawCursor(p);
    if (!S.drawing) return;
    const evs = e.getCoalescedEvents ? e.getCoalescedEvents() : [e];
    for (const ev of evs) { const q = pos(ev); strokeTo(S.last, q); S.last = q; }
    showCurrentFast();
  });
  const up = () => { if (!S.drawing) return; S.drawing = false; afterStroke(); };
  dc.addEventListener("pointerup", up); dc.addEventListener("pointercancel", up); dc.addEventListener("pointerleave", (e) => { if (S.drawing && e.buttons === 0) up(); });
  function showCurrentFast() { const d = dc.getContext("2d"); d.clearRect(0, 0, W, H); d.drawImage(getCanvas(S.cur), 0, 0); }
  function drawCursor(p) {
    const c = $("cursorCv").getContext("2d"); c.clearRect(0, 0, W, H);
    if (S.tool === "fill") return;
    c.strokeStyle = S.tool === "eraser" ? "#e53935" : "#008855"; c.lineWidth = 1.5;
    c.beginPath(); c.arc(p.x, p.y, Math.max(2, S.width * 0.7 / 2), 0, Math.PI * 2); c.stroke();
  }
  let previewTimer = null;
  function afterStroke() {
    S.dirty.add(S.cur); showCurrent();
    clearTimeout(previewTimer); previewTimer = setTimeout(updatePreview, 250);
  }

  // ---- tools ----
  for (const b of document.querySelectorAll(".tool")) b.addEventListener("click", () => setTool(b.dataset.tool));
  function setTool(t) { S.tool = t; for (const b of document.querySelectorAll(".tool")) b.classList.toggle("on", b.dataset.tool === t); }
  const sw = $("swatches");
  for (const c of COLORS) { const d = document.createElement("div"); d.className = "sw"; d.style.background = c; d.dataset.c = c; d.addEventListener("click", () => setColor(c)); sw.appendChild(d); }
  function setColor(c) { S.color = c; $("color").value = c; for (const d of document.querySelectorAll(".sw")) d.classList.toggle("on", d.dataset.c === c); if (S.tool === "eraser") setTool("pen"); }
  $("color").addEventListener("input", (e) => setColor(e.target.value));
  $("width").addEventListener("input", (e) => { S.width = +e.target.value; $("widthVal").textContent = S.width; });
  $("guide").addEventListener("change", drawGuide);
  $("onion").addEventListener("change", drawOnion);
  $("undo").addEventListener("click", undo); $("redo").addEventListener("click", redo);
  function undo() { const st = S.undo[S.cur]; if (!st || !st.length) return; const c = getCanvas(S.cur).getContext("2d"); S.redo[S.cur].push(c.getImageData(0, 0, W, H)); c.putImageData(st.pop(), 0, 0); afterStroke(); }
  function redo() { const st = S.redo[S.cur]; if (!st || !st.length) return; const c = getCanvas(S.cur).getContext("2d"); S.undo[S.cur].push(c.getImageData(0, 0, W, H)); c.putImageData(st.pop(), 0, 0); afterStroke(); }
  $("clear").addEventListener("click", () => { pushUndo(S.cur); getCanvas(S.cur).getContext("2d").clearRect(0, 0, W, H); afterStroke(); });
  $("copyFrom").addEventListener("click", () => {
    const [layer, variant] = S.cur.split("/"); if (!variant) return;
    const base = BASE[layer] === "none" ? null : BASE[layer]; if (!base || base === variant) return;
    pushUndo(S.cur); const c = getCanvas(S.cur).getContext("2d"); c.clearRect(0, 0, W, H); c.drawImage(getCanvas(keyOf(layer, base)), 0, 0); afterStroke();
  });
  $("flipH").addEventListener("click", () => {
    pushUndo(S.cur); const c = getCanvas(S.cur); const ctx = c.getContext("2d");
    const tmp = document.createElement("canvas"); tmp.width = W; tmp.height = H; tmp.getContext("2d").drawImage(c, 0, 0);
    ctx.clearRect(0, 0, W, H); ctx.save(); ctx.translate(W, 0); ctx.scale(-1, 1); ctx.drawImage(tmp, 0, 0); ctx.restore(); afterStroke();
  });
  window.addEventListener("keydown", (e) => {
    if (e.target.tagName === "INPUT" || e.target.tagName === "SELECT") return;
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "z") { e.preventDefault(); e.shiftKey ? redo() : undo(); }
    else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "y") { e.preventDefault(); redo(); }
    else if (e.key === "p" || e.key === "P") setTool("pen");
    else if (e.key === "e" || e.key === "E") setTool("eraser");
    else if (e.key === "g" || e.key === "G") setTool("fill");
    else if (e.key === "[") { S.width = Math.max(1, S.width - 2); $("width").value = S.width; $("widthVal").textContent = S.width; }
    else if (e.key === "]") { S.width = Math.min(60, S.width + 2); $("width").value = S.width; $("widthVal").textContent = S.width; }
  });

  // ---- import / save / load ----
  $("btnImport").addEventListener("click", () => { status("画像を選んでください…"); send("importImage", { key: S.cur }); });
  function importImage(d) {
    if (!d.dataUrl) { status(""); return; }
    const img = new Image();
    img.onload = () => {
      pushUndo(d.key || S.cur);
      const c = getCanvas(d.key || S.cur), ctx = c.getContext("2d");
      ctx.clearRect(0, 0, W, H);
      const s = Math.min(W / img.width, H / img.height);
      const w = img.width * s, h = img.height * s;
      ctx.drawImage(img, (W - w) / 2, H - h - 10, w, h);
      if ($("whiteAlpha").checked) {
        const im = ctx.getImageData(0, 0, W, H), p = im.data;
        for (let i = 0; i < p.length; i += 4) {
          const lum = Math.min(p[i], p[i + 1], p[i + 2]);
          if (lum > 235) p[i + 3] = 0; else if (lum > 200) p[i + 3] = Math.round(p[i + 3] * (235 - lum) / 35);
        }
        ctx.putImageData(im, 0, 0);
      }
      if (d.key) select(d.key); afterStroke(); status("取り込みました");
    };
    img.src = d.dataUrl;
  }
  $("btnSave").addEventListener("click", save);
  function collectParts() {
    const parts = {};
    for (const k of allKeys()) if (hasInk(k)) parts[k] = S.cv[k].toDataURL("image/png");
    return parts;
  }
  function save() {
    const id = ($("charId").value || "mychar").trim().replace(/[^A-Za-z0-9_\-]/g, "_");
    const parts = collectParts();
    if (!parts.body && !parts.head) { status("からだ か あたま を描いてください"); return; }
    status("保存しています…");
    send("save", { id: id, name: $("charName").value || id, personality: $("charPersonality").value || "", parts: parts });
  }
  function loadPackage(d) {
    // d.pkg: character.json; d.parts: {key: dataUrl}
    if (d.pkg) { $("charId").value = d.pkg.id || "mychar"; $("charName").value = d.pkg.name || ""; $("charPersonality").value = d.pkg.personality || ""; }
    let entries = Object.entries(d.parts || {});
    if (Array.isArray(d.list)) entries = d.list.map((x) => [x.key, x.url]);          // from asl.DrawTool
    else if (d.list && d.list.key) entries = [[d.list.key, d.list.url]];              // a single item decodes as an object
    let n = entries.length; if (!n) { updatePreview(); return; }
    for (const [key, url] of entries) {
      const img = new Image();
      img.onload = () => { const c = getCanvas(key).getContext("2d"); c.clearRect(0, 0, W, H); c.drawImage(img, 0, 0, W, H); if (--n === 0) { showCurrent(); updatePreview(); } };
      img.onerror = () => { if (--n === 0) { showCurrent(); updatePreview(); } };
      img.src = url;
    }
    status("読み込みました");
  }

  // ---- preview (ASL.Character on data URLs) ----
  function buildPkg() {
    const pkg = ASL.defaultCharacterJson(($("charId").value || "mychar"), $("charName").value);
    const parts = {};
    for (const g of GROUPS) {
      if (g.variants) {
        const o = {}; let any = false;
        for (const v of g.variants) { const k = keyOf(g.layer, v); if (hasInk(k)) { o[v] = S.cv[k].toDataURL("image/png"); any = true; } }
        if (any) parts[g.layer] = o;
      } else if (hasInk(g.layer)) parts[g.layer] = S.cv[g.layer].toDataURL("image/png");
    }
    pkg.parts = parts; return pkg;
  }
  function updatePreview() {
    const pkg = buildPkg();
    const host = $("preview");
    if (!S.char) {
      S.char = new ASL.Character(pkg, "", host);
      S.char.audioEl = $("voice"); S.char.bubbleHost = $("bubbles"); S.char.bubbleLeft = true;
      const sc = 240 / H; host.style.transform = "translateX(-50%) scale(" + sc + ")";
      requestAnimationFrame(loop);
    } else {
      S.char.pkg = pkg; S.char.setExpression($("exprSel").value || "neutral");
    }
    S.pkg = pkg;
  }
  let lastT = performance.now();
  function loop(now) { const dt = Math.min(0.1, (now - lastT) / 1000); lastT = now; if (S.char) S.char.update(dt); requestAnimationFrame(loop); }
  const es = $("exprSel");
  for (const k of Object.keys(ASL.defaultCharacterJson("x").expressions)) { const o = document.createElement("option"); o.value = k; o.textContent = k; es.appendChild(o); }
  es.addEventListener("change", () => { if (S.char) { S.char.release(); S.char.setExpression(es.value); } });
  for (const b of document.querySelectorAll("#previewCtl button[data-act]")) b.addEventListener("click", () => {
    if (!S.char) return; S.char.release(); S.char.setExpression(es.value);
    S.char.play(b.dataset.act, { target: [900, 200] });
    if (b.dataset.act === "point") setTimeout(() => S.char && S.char.release(), 2500);
  });
  $("talk").addEventListener("click", () => { if (S.char) S.char.say({ text: "こんにちは！よろしくね。", mode: "bubble", dur: 2.5 }); });

  // ---- init ----
  buildLayers(); fitBoard(); drawGuide(); setColor("#222222"); select("body"); updatePreview();
  setTimeout(fitBoard, 300);                       // uihtml は最初のレイアウトが遅れることがある
  if (!S.html) setTimeout(() => { /* standalone dev: nothing to load */ }, 0);
})();
