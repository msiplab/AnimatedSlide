/* 閲覧用の合言葉 (asl.exportStandalone の Passphrase=。0.38.0)
   1 ファイルの HTML の中身 (timeline・キャラクター・画像・声) を合言葉で暗号化して埋め込み、ここで開く。
   暗号は SlideCore の slc.cryptFile と同じ形 (SLCENC1): 合言葉 → PBKDF2-SHA256 → AES-256-GCM、区切りごとに
   IV = nonce 8 バイト + 区切りの番号 4 バイト、AAD = 見出しの行 + "|" + 番号 + "|" + 最後か。中身は gzip した JSON
   {data: {timeline, characters}, files: {"media/…": "data:…"}}。ネットワークには何も送らない (このページの中だけで開く)。
   window.ASL_LOCK = {lang: "ja" | "en", data: "<base64>"} はこのファイルより前に置く。viewer.js は ASL_DEFER で待たせる。 */
(function () {
  "use strict";
  const W = typeof window !== "undefined" ? window : globalThis;
  const L = W.ASL_LOCK || {};
  const T = {
    ja: { head: "🔒 この資料は合言葉で守られています", label: "合言葉", open: "開く", busy: "開いています…",
          wrong: "合言葉が違います (ファイルが壊れていることもあります)", empty: "合言葉を入れてください",
          old: "このブラウザでは開けません。新しい Edge・Chrome・Safari・Firefox で開いてください。",
          note: "合言葉はどこにも送りません。このページの中だけで開きます。" },
    en: { head: "🔒 This material is protected by a passphrase", label: "Passphrase", open: "Open", busy: "Opening…",
          wrong: "Wrong passphrase (or the file is damaged)", empty: "Enter the passphrase",
          old: "This browser cannot open it. Use a recent Edge, Chrome, Safari or Firefox.",
          note: "The passphrase is not sent anywhere. The page opens on this device only." }
  }[L.lang === "en" ? "en" : "ja"];
  const enc = new TextEncoder(), dec = new TextDecoder();

  function unb64(s) {
    const bin = atob(String(s)), u = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) u[i] = bin.charCodeAt(i);
    return u;
  }
  async function unlock(pass, bytes) {
    const subtle = W.crypto && W.crypto.subtle;
    if (!subtle || typeof DecompressionStream === "undefined") throw new Error("old");
    const nl1 = bytes.indexOf(10), nl2 = bytes.indexOf(10, nl1 + 1);
    if (nl1 < 0 || nl2 < 0 || dec.decode(bytes.subarray(0, nl1)) !== "SLCENC1") throw new Error("format");
    const head = dec.decode(bytes.subarray(nl1 + 1, nl2)), hd = JSON.parse(head);
    const base = await subtle.importKey("raw", enc.encode(pass), "PBKDF2", false, ["deriveKey"]);
    const key = await subtle.deriveKey({ name: "PBKDF2", hash: "SHA-256", salt: unb64(hd.salt), iterations: Number(hd.iter) },
      base, { name: "AES-GCM", length: 256 }, false, ["decrypt"]);
    const nonce = unb64(hd.nonce), parts = [];
    let pos = nl2 + 1, i = 0;
    while (pos < bytes.length) {
      if (pos + 4 > bytes.length) throw new Error("auth");
      const m = new DataView(bytes.buffer, bytes.byteOffset + pos, 4).getUint32(0);
      const c = bytes.subarray(pos + 4, pos + 4 + m);
      if (c.length < m) throw new Error("auth");
      pos += 4 + m;
      const iv = new Uint8Array(12); iv.set(nonce, 0); new DataView(iv.buffer).setUint32(8, i);
      const last = pos >= bytes.length;
      try {
        parts.push(new Uint8Array(await subtle.decrypt({ name: "AES-GCM", iv, additionalData: enc.encode(head + "|" + i + "|" + (last ? 1 : 0)) }, key, c)));
      } catch (e) { throw new Error("auth"); }
      i++;
    }
    if (!i) throw new Error("auth");
    const stream = new Blob(parts).stream().pipeThrough(new DecompressionStream("gzip"));
    return JSON.parse(await new Response(stream).text());
  }

  function build() {
    const box = document.createElement("div"); box.id = "aslLock";
    box.innerHTML = '<form autocomplete="off"><div class="lk-title"></div><div class="lk-head"></div>' +
      '<label for="aslLockPass"></label><input id="aslLockPass" type="password">' +
      '<button type="submit"></button><div class="lk-err"></div><div class="lk-note"></div></form>';
    const $ = (s) => box.querySelector(s);
    $(".lk-title").textContent = document.title || "";
    $(".lk-head").textContent = T.head;
    $("label").textContent = T.label;
    $("button").textContent = T.open;
    $(".lk-note").textContent = T.note;
    const stop = (e) => e.stopPropagation();                       // 合言葉の欄のキーでスライドを送らない
    for (const ev of ["keydown", "keyup", "keypress", "mousedown", "click", "wheel"]) box.addEventListener(ev, stop);
    $("form").addEventListener("submit", async (e) => {
      e.preventDefault();
      const pass = $("input").value, err = $(".lk-err");
      if (!pass) { err.textContent = T.empty; return; }
      $("button").disabled = true; $("input").disabled = true; err.textContent = T.busy; err.className = "lk-err busy";
      try {
        const P = await unlock(pass, unb64(L.data));
        window.ASL_DATA = P.data; window.ASL_FILES = P.files; window.ASL_DEFER = false;
        L.data = null; box.remove();
        if (window.ASL && window.ASL.load) window.ASL.load();
      } catch (x) {
        err.className = "lk-err";
        err.textContent = x && x.message === "old" ? T.old : T.wrong;
        $("button").disabled = false; $("input").disabled = false; $("input").select(); $("input").focus();
      }
    });
    document.body.appendChild(box);
    setTimeout(() => $("input").focus(), 50);
  }
  if (typeof document !== "undefined") { if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", build); else build(); }
  if (typeof module !== "undefined") module.exports = { unlock, unb64 };   // テスト (node) から
})();
