/* AnimatedSlide PWA: .aslpres (zip) をブラウザだけで開く。
   zip は自前で読み (目次 → 各ファイル)、deflate はブラウザ内蔵の DecompressionStream で戻す。外部ライブラリなし。
   読んだ素材は blob: URL にして window.ASL_FILES に、timeline.json / character.json は window.ASL_DATA に入れ、
   viewer.js の ASL.load() を呼ぶ (ASL.res がこれらを見る)。                                                      */
(function () {
  "use strict";
  const ASL = window.ASL;
  const $ = (id) => document.getElementById(id);
  const MIME = { png: "image/png", jpg: "image/jpeg", jpeg: "image/jpeg", gif: "image/gif", svg: "image/svg+xml", webp: "image/webp",
                 avif: "image/avif", bmp: "image/bmp",
                 wav: "audio/wav", mp3: "audio/mpeg", ogg: "audio/ogg", m4a: "audio/mp4", webm: "video/webm", mp4: "video/mp4", json: "application/json" };

  if ("serviceWorker" in navigator && location.protocol !== "file:") {
    navigator.serviceWorker.register("sw.js").catch(() => { /* オフライン用。失敗しても動く */ });
  }

  function status(t) { const el = $("openStatus"); if (el) el.textContent = t || ""; if (ASL.send) ASL.send("pwa", { status: t || "" }); }   // MATLAB (uihtml) からのテストにも見える

  // ---------- zip ----------
  async function inflate(bytes, method) {
    if (method === 0) return bytes;
    if (method !== 8) throw new Error("この圧縮方式 (" + method + ") は読めません");
    if (typeof DecompressionStream === "undefined") throw new Error("このブラウザは DecompressionStream に対応していません (Chrome 80+ / Edge / Firefox 113+ / Safari 16.4+)");
    const ds = new DecompressionStream("deflate-raw");
    const buf = await new Response(new Blob([bytes]).stream().pipeThrough(ds)).arrayBuffer();
    return new Uint8Array(buf);
  }
  async function readZip(buf) {
    const u8 = new Uint8Array(buf), dv = new DataView(buf), td = new TextDecoder();
    let eocd = -1;
    for (let i = u8.length - 22; i >= Math.max(0, u8.length - 65557); i--) { if (dv.getUint32(i, true) === 0x06054b50) { eocd = i; break; } }
    if (eocd < 0) throw new Error("zip (.aslpres) ではありません");
    const n = dv.getUint16(eocd + 10, true), cd = dv.getUint32(eocd + 16, true);
    const files = {};
    let p = cd;
    for (let k = 0; k < n; k++) {
      if (dv.getUint32(p, true) !== 0x02014b50) throw new Error("zip の目次が壊れています");
      const method = dv.getUint16(p + 10, true), csize = dv.getUint32(p + 20, true);
      const nlen = dv.getUint16(p + 28, true), xlen = dv.getUint16(p + 30, true), clen = dv.getUint16(p + 32, true);
      const loff = dv.getUint32(p + 42, true);
      const name = td.decode(u8.subarray(p + 46, p + 46 + nlen));
      p += 46 + nlen + xlen + clen;
      if (name.endsWith("/")) continue;
      if (dv.getUint32(loff, true) !== 0x04034b50) throw new Error("zip の項目が壊れています: " + name);
      const lnlen = dv.getUint16(loff + 26, true), lxlen = dv.getUint16(loff + 28, true);
      const start = loff + 30 + lnlen + lxlen;
      files[name] = await inflate(u8.subarray(start, start + csize), method);
    }
    return files;
  }

  // ---------- open ----------
  const urls = [];
  function revokeAll() { for (const u of urls) URL.revokeObjectURL(u); urls.length = 0; }
  async function openBuffer(buf, label) {
    status("読み込んでいます…");
    const files = await readZip(buf);
    if (!files["timeline.json"]) throw new Error("timeline.json が入っていません (AnimatedSlide の .aslpres ではないようです)");
    const td = new TextDecoder();
    const data = { timeline: JSON.parse(td.decode(files["timeline.json"])), characters: {} };
    let manifest = null;
    if (files["manifest.json"]) { try { manifest = JSON.parse(td.decode(files["manifest.json"])); } catch (e) { manifest = null; } }
    revokeAll();
    const map = {};
    for (const name of Object.keys(files)) {
      if (name.endsWith("character.json")) data.characters[name] = JSON.parse(td.decode(files[name]));
      else if (name.startsWith("media/")) {
        const ext = name.split(".").pop().toLowerCase();
        const u = URL.createObjectURL(new Blob([files[name]], { type: MIME[ext] || "application/octet-stream" }));
        urls.push(u); map[name] = u;
      }
    }
    window.ASL_DATA = data; window.ASL_FILES = map;
    document.title = (manifest && manifest.title) || label || "AnimatedSlide";
    $("open").classList.add("hide");
    status("");
    ASL.state.slide = 1; ASL.state.step = 0;
    await ASL.load();
  }
  async function openFile(file) {
    try { await openBuffer(await file.arrayBuffer(), file.name.replace(/\.aslpres$/i, "")); }
    catch (e) { status("開けません: " + (e && e.message ? e.message : e)); $("open").classList.remove("hide"); }
  }
  function keep(url, buf) {
    // 一度開いた資料をオフライン用に取っておく (sw.js の TALKS と同じ名前と鍵。初めて開いたときは
    // service worker がまだページを受け持っていないので、ここで入れないとオフラインで開けない)
    try {
      const u = new URL(url, location.href);
      if (u.origin !== location.origin || !window.caches) return;
      caches.open("asl-pwa-talks").then((c) => c.put(u.origin + u.pathname,
        new Response(buf.slice(0), { headers: { "Content-Type": "application/octet-stream" } }))).catch(() => {});
    } catch (e) { /* 取っておけなくても開くのには困らない */ }
  }
  async function openUrl(url) {
    try {
      status("取り寄せています… " + url);
      const r = await fetch(url);
      if (!r.ok) throw new Error(r.status + " " + r.statusText);
      const buf = await r.arrayBuffer();
      keep(url, buf);
      await openBuffer(buf, url.split("/").pop().replace(/\.aslpres$/i, ""));
    } catch (e) {
      // オフラインで取り寄せられないとき: 一度このビューワーで開いた資料は service worker が返すので、それ以外の案内
      status("開けません: " + (e && e.message ? e.message : e) +
             "（オフラインのときは、一度このビューワーで開いた資料だけが開けます。ほかの資料は［ファイルを選ぶ］で手元の .aslpres を選んでください）");
      $("open").classList.remove("hide");
    }
  }
  ASL.openPackageFile = openFile;
  ASL.openPackageUrl = openUrl;

  // ---------- UI ----------
  const drop = $("open");
  $("openInput").addEventListener("change", (e) => { const f = e.target.files && e.target.files[0]; if (f) openFile(f); });
  $("openPick").addEventListener("click", () => $("openInput").click());
  ["dragenter", "dragover"].forEach((t) => drop.addEventListener(t, (e) => { e.preventDefault(); drop.classList.add("over"); }));
  ["dragleave", "drop"].forEach((t) => drop.addEventListener(t, (e) => { e.preventDefault(); drop.classList.remove("over"); }));
  drop.addEventListener("drop", (e) => { const f = e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0]; if (f) openFile(f); });
  document.addEventListener("dragover", (e) => e.preventDefault());
  document.addEventListener("drop", (e) => { e.preventDefault(); const f = e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0]; if (f) openFile(f); });
  $("openUrlBtn").addEventListener("click", () => { const u = $("openUrl").value.trim(); if (u) openUrl(u); });
  $("openUrl").addEventListener("keydown", (e) => { if (e.key === "Enter") { const u = e.target.value.trim(); if (u) openUrl(u); } });
  const fsBtn = $("fsBtn");
  if (fsBtn) fsBtn.addEventListener("click", () => { if (ASL.toggleFullscreen) ASL.toggleFullscreen(); });
  // 発表中に O で別のファイルを開く
  document.addEventListener("keydown", (e) => {
    if ((e.key === "o" || e.key === "O") && !e.ctrlKey && !e.metaKey && drop.classList.contains("hide")) drop.classList.remove("hide");
    else if (e.key === "Escape" && !drop.classList.contains("hide") && ASL.state.tl) drop.classList.add("hide");
  });
  // ?open=<url> で直接開く (研究室のサーバーに置いた .aslpres へのリンク)
  const q = new URLSearchParams(location.search).get("open") || document.body.dataset.open;   // data-open はテスト用 (uihtml は ? を付けられない)
  if (q) openUrl(q);
  // インストールしたアプリに .aslpres を関連付けたとき (Chrome / Edge の File Handling API)
  if ("launchQueue" in window && window.launchQueue.setConsumer) {
    window.launchQueue.setConsumer(async (params) => {
      if (!params.files || !params.files.length) return;
      try { openFile(await params.files[0].getFile()); } catch (e) { status("開けません: " + e); }
    });
  }
})();
