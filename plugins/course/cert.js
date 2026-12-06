/* 修了証のコード (plugins/course)。外部のライブラリなし。発表画面 (page.js)・講師の道具 (tool.html)・node のテストで共用。
   window.ASLCert = {makeKeys, seal, open, certNo, pack, unpack, b32enc, b32dec, qr, pdf, FIELDS}

   コード: "ASL1-" + Crockford の base32 (5 文字ごとに "-")。中身 (バイト):
     [1 = 版][kid 2 = 講師の公開鍵の SHA-256 の先頭][使い捨ての公開鍵 33 (P-256 の圧縮形)][暗号文 + 認証タグ 12]
   暗号: 使い捨ての鍵と講師の公開鍵で ECDH → HKDF-SHA256 (salt = kid, info = "asl-cert-1") → AES-256-GCM
         (鍵は 1 回だけ使うので IV は 0。先頭の 3 バイトを AAD に)。中身を読めるのは講師の秘密鍵だけ。1 文字でも変えると開けない。
   ただし公開鍵は資料に入っているので、ページを読み解けば作り話の中身でコードを作れる (サーバーなしの限界。提出は学務情報システムの小テストで、本人と時刻はそちらが記録する)。
   中身 (pack): [選んだ項目の印 1][在籍番号] + 選んだ項目 (FIELDS の順)。項目は講師が選ぶ (少ないほどコードが短い)。           */
(function (root) {
  "use strict";
  const enc = new TextEncoder(), dec = new TextDecoder();
  const subtle = () => (root.crypto && root.crypto.subtle) || require("crypto").webcrypto.subtle;
  const rand = (n) => { const a = new Uint8Array(n); ((root.crypto && root.crypto.getRandomValues) ? root.crypto : require("crypto").webcrypto).getRandomValues(a); return a; };
  const cat = (...as) => { const n = as.reduce((s, a) => s + a.length, 0), o = new Uint8Array(n); let i = 0; for (const a of as) { o.set(a, i); i += a.length; } return o; };
  const b64 = (u) => { let s = ""; for (const x of u) s += String.fromCharCode(x); return btoa(s); };
  const unb64 = (s) => Uint8Array.from(atob(String(s).replace(/\s+/g, "")), (c) => c.charCodeAt(0));
  const hex = (u) => Array.from(u, (x) => x.toString(16).padStart(2, "0")).join("");
  const sha256 = async (u) => new Uint8Array(await subtle().digest("SHA-256", u));

  // ---------- base32 (Crockford: 0-9 A-Z から I L O U を除く。読み間違えやすい文字は読むときに直す) ----------
  const B32 = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
  function b32enc(u) {
    let out = "", buf = 0, n = 0;
    for (const x of u) { buf = (buf << 8) | x; n += 8; while (n >= 5) { out += B32[(buf >>> (n - 5)) & 31]; n -= 5; } buf &= 0xff; }
    if (n > 0) out += B32[(buf << (5 - n)) & 31];
    return out;
  }
  function b32dec(s) {
    s = String(s).toUpperCase().replace(/[^0-9A-Z]/g, "").replace(/O/g, "0").replace(/[IL]/g, "1");
    const out = []; let buf = 0, n = 0;
    for (const c of s) { const v = B32.indexOf(c); if (v < 0) throw new Error("bad char " + c); buf = (buf << 5) | v; n += 5; if (n >= 8) { out.push((buf >>> (n - 8)) & 0xff); n -= 8; } buf &= 0xff; }
    return new Uint8Array(out);
  }
  const group = (s) => s.match(/.{1,5}/g).join("-");

  // ---------- 中身 ----------
  // 項目 (印のビット順)。sid (在籍番号) はいつも入る
  const FIELDS = ["course", "score", "time", "tasks", "name", "duration", "seen"];
  const EPOCH = Date.UTC(2020, 0, 1);
  function pack(f) {
    const parts = [], str = (s) => { const b = enc.encode(String(s || "")).slice(0, 255); parts.push(Uint8Array.of(b.length), b); };
    let mask = 0;
    FIELDS.forEach((k, i) => { if (f[k] != null) mask |= 1 << i; });
    parts.push(Uint8Array.of(mask));
    str(f.sid);
    if (f.course != null) { str(f.course.id); parts.push(Uint8Array.of((f.course.hash >>> 8) & 255, f.course.hash & 255)); }
    if (f.score != null) parts.push(Uint8Array.of(Math.min(255, f.score.correct), Math.min(255, f.score.total), f.score.pass == null ? 255 : Math.min(100, f.score.pass)));
    if (f.time != null) { const m = Math.max(0, Math.round((Date.parse(f.time) - EPOCH) / 60000)); parts.push(Uint8Array.of(m >>> 24, (m >>> 16) & 255, (m >>> 8) & 255, m & 255)); }
    if (f.tasks != null) {
      const t = f.tasks.slice(0, 255);
      parts.push(Uint8Array.of(t.length), Uint8Array.from(t, (x) => Math.min(15, x.attempts | 0) | (x.passed ? 16 : 0) | (x.first ? 32 : 0) | (x.answered ? 64 : 0)));
    }
    if (f.name != null) str(f.name);
    if (f.duration != null) { const d = Math.min(65535, Math.round(f.duration)); parts.push(Uint8Array.of(d >>> 8, d & 255)); }
    if (f.seen != null) parts.push(Uint8Array.of(Math.min(255, f.seen.seen), Math.min(255, f.seen.total)));
    return cat(...parts);
  }
  function unpack(u) {
    let i = 0;
    const byte = () => { if (i >= u.length) throw new Error("short"); return u[i++]; };
    const str = () => { const n = byte(); const s = dec.decode(u.slice(i, i + n)); i += n; return s; };
    const mask = byte(), f = { sid: str() };
    const has = (k) => (mask >> FIELDS.indexOf(k)) & 1;
    if (has("course")) { const id = str(); f.course = { id, hash: (byte() << 8) | byte() }; }
    if (has("score")) { const c = byte(), t = byte(), p = byte(); f.score = { correct: c, total: t, pass: p === 255 ? null : p }; }
    if (has("time")) { const m = ((byte() << 24) >>> 0) + (byte() << 16) + (byte() << 8) + byte(); f.time = new Date(EPOCH + m * 60000).toISOString(); }
    if (has("tasks")) { const n = byte(); f.tasks = []; for (let k = 0; k < n; k++) { const b = byte(); f.tasks.push({ attempts: b & 15, passed: !!(b & 16), first: !!(b & 32), answered: !!(b & 64) }); } }
    if (has("name")) f.name = str();
    if (has("duration")) f.duration = (byte() << 8) | byte();
    if (has("seen")) { const a = byte(), b = byte(); f.seen = { seen: a, total: b }; }
    return f;
  }

  // ---------- 鍵 ----------
  const EC = { name: "ECDH", namedCurve: "P-256" };
  async function kidOf(spki) { return (await sha256(spki)).slice(0, 2); }
  // 講師の鍵の組。passphrase があれば秘密鍵を PBKDF2 (20 万回) + AES-GCM で包む
  async function makeKeys(passphrase) {
    const kp = await subtle().generateKey(EC, true, ["deriveBits"]);
    const spki = new Uint8Array(await subtle().exportKey("spki", kp.publicKey));
    const pkcs8 = new Uint8Array(await subtle().exportKey("pkcs8", kp.privateKey));
    const kid = hex(await kidOf(spki));
    const pub = { type: "asl-cert-public-key", version: 1, kid, alg: "ECDH-P256", spki: b64(spki) };
    const priv = { type: "asl-cert-private-key", version: 1, kid, alg: "ECDH-P256" };
    if (passphrase) {
      const salt = rand(16), iv = rand(12);
      const k = await passKey(passphrase, salt);
      priv.enc = { kdf: "PBKDF2-SHA256", iter: 200000, salt: b64(salt), iv: b64(iv),
                   data: b64(new Uint8Array(await subtle().encrypt({ name: "AES-GCM", iv }, k, pkcs8))) };
    } else priv.pkcs8 = b64(pkcs8);
    return { pub, priv };
  }
  async function passKey(pass, salt, iter) {
    const base = await subtle().importKey("raw", enc.encode(pass), "PBKDF2", false, ["deriveKey"]);
    return subtle().deriveKey({ name: "PBKDF2", hash: "SHA-256", salt, iterations: iter || 200000 }, base, { name: "AES-GCM", length: 256 }, false, ["encrypt", "decrypt"]);
  }
  async function privateKey(priv, passphrase) {
    let pkcs8;
    if (priv.enc) {
      if (!passphrase) throw new Error("passphrase");
      const k = await passKey(passphrase, unb64(priv.enc.salt), priv.enc.iter);
      try { pkcs8 = new Uint8Array(await subtle().decrypt({ name: "AES-GCM", iv: unb64(priv.enc.iv) }, k, unb64(priv.enc.data))); }
      catch (e) { throw new Error("passphrase"); }
    } else pkcs8 = unb64(priv.pkcs8);
    return subtle().importKey("pkcs8", pkcs8, EC, false, ["deriveBits"]);
  }
  // P-256 の点の圧縮・展開 (y² = x³ - 3x + b、p ≡ 3 mod 4 なので平方根は (p+1)/4 乗)
  const P = (1n << 256n) - (1n << 224n) + (1n << 192n) + (1n << 96n) - 1n;
  const Bc = 0x5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604bn;
  const big = (u) => BigInt("0x" + (hex(u) || "0"));
  const bytes32 = (v) => { const h = v.toString(16).padStart(64, "0"); return Uint8Array.from(h.match(/../g), (x) => parseInt(x, 16)); };
  function powmod(b, e, m) { let r = 1n; b %= m; while (e > 0n) { if (e & 1n) r = (r * b) % m; b = (b * b) % m; e >>= 1n; } return r; }
  const compress = (raw) => cat(Uint8Array.of(2 + (raw[64] & 1)), raw.slice(1, 33));
  function decompress(c) {
    const x = big(c.slice(1, 33));
    let y = powmod(((x * x % P) * x - 3n * x + Bc) % P + P, (P + 1n) / 4n, P);
    if (Number(y & 1n) !== (c[0] & 1)) y = P - y;
    return cat(Uint8Array.of(4), bytes32(x), bytes32(y));
  }
  async function aesKey(secret, kid) {
    const ikm = await subtle().importKey("raw", secret, "HKDF", false, ["deriveKey"]);
    return subtle().deriveKey({ name: "HKDF", hash: "SHA-256", salt: kid, info: enc.encode("asl-cert-1") }, ikm, { name: "AES-GCM", length: 256 }, false, ["encrypt", "decrypt"]);
  }
  const GCM = (aad) => ({ name: "AES-GCM", iv: new Uint8Array(12), additionalData: aad, tagLength: 96 });

  // 項目 → コード (pub = 講師の公開鍵の JSON か spki の base64)
  async function seal(fields, pub) {
    const spki = unb64(typeof pub === "string" ? pub : pub.spki);
    const kid = await kidOf(spki);
    const teacher = await subtle().importKey("spki", spki, EC, false, []);
    const eph = await subtle().generateKey(EC, true, ["deriveBits"]);
    const secret = new Uint8Array(await subtle().deriveBits({ name: "ECDH", public: teacher }, eph.privateKey, 256));
    const head = cat(Uint8Array.of(1), kid);
    const ct = new Uint8Array(await subtle().encrypt(GCM(head), await aesKey(secret, kid), pack(fields)));
    const ephRaw = new Uint8Array(await subtle().exportKey("raw", eph.publicKey));
    return "ASL1-" + group(b32enc(cat(head, compress(ephRaw), ct)));
  }
  // コード → {ok, fields, kid, certNo} か {ok: false, error: "format" | "key" | "tampered" | "passphrase"}
  async function open(code, priv, passphrase, keyObj) {
    let u;
    try { const m = /ASL1[-\s]*([0-9A-Za-z\-\s]+)/.exec(String(code)); u = b32dec(m[1]); } catch (e) { return { ok: false, error: "format" }; }
    if (u.length < 1 + 2 + 33 + 12 + 2 || u[0] !== 1) return { ok: false, error: "format" };
    const head = u.slice(0, 3), kid = hex(u.slice(1, 3));
    if (priv && priv.kid && priv.kid !== kid) return { ok: false, error: "key", kid };
    let key;
    try { key = keyObj || await privateKey(priv, passphrase); } catch (e) { return { ok: false, error: String(e.message) === "passphrase" ? "passphrase" : "key", kid }; }
    try {
      const ephPub = await subtle().importKey("raw", decompress(u.slice(3, 36)), EC, false, []);
      const secret = new Uint8Array(await subtle().deriveBits({ name: "ECDH", public: ephPub }, key, 256));
      const plain = new Uint8Array(await subtle().decrypt(GCM(head), await aesKey(secret, u.slice(1, 3)), u.slice(36)));
      return { ok: true, kid, fields: unpack(plain), certNo: await certNo(code) };
    } catch (e) { return { ok: false, error: "tampered", kid }; }
  }
  // 修了証の番号 (コードの SHA-256 の先頭 40 ビット。控えの PDF と提出された回答を見比べる)
  async function certNo(code) {
    const m = /ASL1[-\s]*([0-9A-Za-z\-\s]+)/.exec(String(code));
    const s = b32enc((await sha256(b32dec(m[1]))).slice(0, 5));    // 8 文字
    return s.slice(0, 4) + "-" + s.slice(4);
  }
  // 課題の情報の印 (科目の id と問題の id から。違う資料・版のコードを見分ける)
  function courseHash(id, quizIds) {
    let h = 0x811c9dc5;
    for (const c of enc.encode(String(id) + "|" + quizIds.join(","))) { h ^= c; h = Math.imul(h, 16777619) >>> 0; }
    return (h ^ (h >>> 16)) & 0xffff;
  }

  // ---------- QR コード (バイト・誤り訂正 M・版は自動。Nayuki の QR Code generator と同じ手順) ----------
  const ECC_M = [-1, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, 26, 26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28];
  const BLK_M = [-1, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16, 17, 17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45, 47, 49];
  function rawModules(v) { let r = (16 * v + 128) * v + 64; if (v >= 2) { const na = Math.floor(v / 7) + 2; r -= (25 * na - 10) * na - 55; if (v >= 7) r -= 36; } return r; }
  const dataCodewords = (v) => Math.floor(rawModules(v) / 8) - ECC_M[v] * BLK_M[v];
  function gfMul(x, y) { let z = 0; for (let i = 7; i >= 0; i--) { z = (z << 1) ^ ((z >>> 7) * 0x11d); z ^= ((y >>> i) & 1) * x; } return z & 255; }
  function rsDivisor(deg) {
    const r = new Array(deg).fill(0); r[deg - 1] = 1; let root = 1;
    for (let i = 0; i < deg; i++) { for (let j = 0; j < deg; j++) { r[j] = gfMul(r[j], root); if (j + 1 < deg) r[j] ^= r[j + 1]; } root = gfMul(root, 2); }
    return r;
  }
  function rsRemainder(data, div) {
    const r = div.map(() => 0);
    for (const b of data) { const f = b ^ r.shift(); r.push(0); div.forEach((c, i) => { r[i] ^= gfMul(c, f); }); }
    return r;
  }
  function qr(text) {
    const data = typeof text === "string" ? enc.encode(text) : text;
    let v = 1;
    for (; v <= 40; v++) if (4 + (v <= 9 ? 8 : 16) + data.length * 8 <= dataCodewords(v) * 8) break;
    if (v > 40) throw new Error("too long for a QR code");
    const bits = [], put = (val, n) => { for (let i = n - 1; i >= 0; i--) bits.push((val >>> i) & 1); };
    put(4, 4); put(data.length, v <= 9 ? 8 : 16); for (const b of data) put(b, 8);
    const cap = dataCodewords(v) * 8;
    put(0, Math.min(4, cap - bits.length)); put(0, (8 - bits.length % 8) % 8);
    for (let pad = 0xec; bits.length < cap; pad ^= 0xec ^ 0x11) put(pad, 8);
    const cw = []; for (let i = 0; i < bits.length; i += 8) cw.push(parseInt(bits.slice(i, i + 8).join(""), 2));
    // 誤り訂正と並べ替え
    const nb = BLK_M[v], el = ECC_M[v], raw = Math.floor(rawModules(v) / 8), nShort = nb - raw % nb, shortLen = Math.floor(raw / nb);
    const div = rsDivisor(el), blocks = [];
    for (let i = 0, k = 0; i < nb; i++) {
      const d = cw.slice(k, k + shortLen - el + (i < nShort ? 0 : 1)); k += d.length;
      const e = rsRemainder(d, div); if (i < nShort) d.push(0); blocks.push(d.concat(e));
    }
    const all = [];
    for (let i = 0; i < blocks[0].length; i++) blocks.forEach((b, j) => { if (i !== shortLen - el || j >= nShort) all.push(b[i]); });
    // 図形
    const n = v * 4 + 17, M = [...Array(n)].map(() => new Array(n).fill(false)), F = [...Array(n)].map(() => new Array(n).fill(false));
    const set = (x, y, d) => { M[y][x] = d; F[y][x] = true; };
    for (let i = 0; i < n; i++) { set(6, i, i % 2 === 0); set(i, 6, i % 2 === 0); }
    const finder = (cx, cy) => { for (let dy = -4; dy <= 4; dy++) for (let dx = -4; dx <= 4; dx++) { const d = Math.max(Math.abs(dx), Math.abs(dy)), x = cx + dx, y = cy + dy; if (x >= 0 && x < n && y >= 0 && y < n) set(x, y, d !== 2 && d !== 4); } };
    finder(3, 3); finder(n - 4, 3); finder(3, n - 4);
    const al = []; if (v > 1) { const na = Math.floor(v / 7) + 2, step = v === 32 ? 26 : Math.ceil((v * 4 + 4) / (na * 2 - 2)) * 2; al.push(6); for (let p = n - 7; al.length < na; p -= step) al.splice(1, 0, p); }
    al.forEach((x, i) => al.forEach((y, j) => {
      if ((i === 0 && j === 0) || (i === 0 && j === al.length - 1) || (i === al.length - 1 && j === 0)) return;
      for (let dy = -2; dy <= 2; dy++) for (let dx = -2; dx <= 2; dx++) set(x + dx, y + dy, Math.max(Math.abs(dx), Math.abs(dy)) !== 1);
    }));
    const format = (mask) => {
      const d = (0 << 3) | mask; let r = d; for (let i = 0; i < 10; i++) r = (r << 1) ^ ((r >>> 9) * 0x537);
      const b = ((d << 10) | r) ^ 0x5412, bit = (i) => ((b >>> i) & 1) === 1;
      for (let i = 0; i <= 5; i++) set(8, i, bit(i));
      set(8, 7, bit(6)); set(8, 8, bit(7)); set(7, 8, bit(8));
      for (let i = 9; i < 15; i++) set(14 - i, 8, bit(i));
      for (let i = 0; i < 8; i++) set(n - 1 - i, 8, bit(i));
      for (let i = 8; i < 15; i++) set(8, n - 15 + i, bit(i));
      set(8, n - 8, true);
    };
    format(0);
    if (v >= 7) {
      let r = v; for (let i = 0; i < 12; i++) r = (r << 1) ^ ((r >>> 11) * 0x1f25);
      const b = (v << 12) | r;
      for (let i = 0; i < 18; i++) { const d = ((b >>> i) & 1) === 1, a = n - 11 + i % 3, c = Math.floor(i / 3); set(a, c, d); set(c, a, d); }
    }
    let i = 0;
    for (let right = n - 1; right >= 1; right -= 2) {
      if (right === 6) right = 5;
      for (let vert = 0; vert < n; vert++) for (let j = 0; j < 2; j++) {
        const x = right - j, up = ((right + 1) & 2) === 0, y = up ? n - 1 - vert : vert;
        if (!F[y][x] && i < all.length * 8) { M[y][x] = ((all[i >>> 3] >>> (7 - (i & 7))) & 1) === 1; i++; }
      }
    }
    const masks = [(x, y) => (x + y) % 2 === 0, (x, y) => y % 2 === 0, (x) => x % 3 === 0, (x, y) => (x + y) % 3 === 0,
      (x, y) => (Math.floor(x / 3) + Math.floor(y / 2)) % 2 === 0, (x, y) => (x * y) % 2 + (x * y) % 3 === 0,
      (x, y) => ((x * y) % 2 + (x * y) % 3) % 2 === 0, (x, y) => ((x + y) % 2 + (x * y) % 3) % 2 === 0];
    const apply = (m) => { for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) if (!F[y][x] && masks[m](x, y)) M[y][x] = !M[y][x]; };
    let best = 0, bestP = Infinity;
    for (let m = 0; m < 8; m++) { apply(m); format(m); const p = penalty(M, n); if (p < bestP) { bestP = p; best = m; } apply(m); }
    apply(best); format(best);
    return M;
  }
  function penalty(M, n) {       // 同じ色の並び・2×2・ファインダーに似た形・色の偏り
    let p = 0, dark = 0;
    const line = (get) => {
      let run = 1, s = "";
      for (let i = 0; i < n; i++) {
        const c = get(i); s += c ? "1" : "0";
        if (i > 0 && c === get(i - 1)) { run++; if (run === 5) p += 3; else if (run > 5) p++; } else run = 1;
      }
      p += 40 * ((s.match(/(?=10111010000|00001011101)/g) || []).length);
    };
    for (let y = 0; y < n; y++) { line((x) => M[y][x]); for (let x = 0; x < n; x++) if (M[y][x]) dark++; }
    for (let x = 0; x < n; x++) line((y) => M[y][x]);
    for (let y = 0; y < n - 1; y++) for (let x = 0; x < n - 1; x++) { const c = M[y][x]; if (c === M[y][x + 1] && c === M[y + 1][x] && c === M[y + 1][x + 1]) p += 3; }
    p += 10 * Math.floor(Math.abs(dark * 20 - n * n * 10) / (n * n));
    return p;
  }

  // ---------- PDF (1 ページ。下地は JPEG、QR コードは図形で描く。日本語の文字は下地の画像に) ----------
  // o = {jpeg: Uint8Array, imgW, imgH, pageW, pageH (pt), qr: 行列, qrBox: [x, y (左上), size] (pt), title, subject, keywords}
  function pdf(o) {
    const W = o.pageW || 842, H = o.pageH || 595;
    const str = (s) => { s = String(s || ""); if (/^[\x20-\x7e]*$/.test(s)) return "(" + s.replace(/[\\()]/g, "\\$&") + ")";
      let h = "FEFF"; for (const c of s) { const cp = c.codePointAt(0); const u = cp > 0xffff ? [0xd800 + ((cp - 0x10000) >> 10), 0xdc00 + ((cp - 0x10000) & 0x3ff)] : [cp]; u.forEach((x) => { h += x.toString(16).padStart(4, "0"); }); } return "<" + h.toUpperCase() + ">"; };
    let content = "q " + W + " 0 0 " + H + " 0 0 cm /Im1 Do Q\n";
    if (o.qr) {
      const N = o.qr.length, [qx, qy, qs] = o.qrBox, m = qs / (N + 8);
      content += "1 g " + qx + " " + (H - qy - qs) + " " + qs + " " + qs + " re f\n0 g\n";
      for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) if (o.qr[y][x]) content += (qx + (x + 4) * m).toFixed(3) + " " + (H - qy - (y + 5) * m).toFixed(3) + " " + m.toFixed(3) + " " + m.toFixed(3) + " re\n";
      content += "f\n";
    }
    const d = new Date(), pad = (x) => String(x).padStart(2, "0");
    const when = "D:" + d.getUTCFullYear() + pad(d.getUTCMonth() + 1) + pad(d.getUTCDate()) + pad(d.getUTCHours()) + pad(d.getUTCMinutes()) + pad(d.getUTCSeconds()) + "Z";
    const objs = [
      "<< /Type /Catalog /Pages 2 0 R >>",
      "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
      "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 " + W + " " + H + "] /Resources << /XObject << /Im1 4 0 R >> >> /Contents 5 0 R >>",
      [enc.encode("<< /Type /XObject /Subtype /Image /Width " + o.imgW + " /Height " + o.imgH + " /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length " + o.jpeg.length + " >>\nstream\n"), o.jpeg, enc.encode("\nendstream")],
      "<< /Length " + enc.encode(content).length + " >>\nstream\n" + content + "endstream",
      "<< /Title " + str(o.title) + " /Subject " + str(o.subject) + " /Keywords " + str(o.keywords) + " /Producer (AnimatedSlide) /CreationDate (" + when + ") >>"
    ];
    const parts = [enc.encode("%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")], offs = [];
    let len = parts[0].length;
    objs.forEach((ob, i) => {
      offs.push(len);
      const chunks = [enc.encode((i + 1) + " 0 obj\n"), ...(Array.isArray(ob) ? ob : [enc.encode(ob)]), enc.encode("\nendobj\n")];
      chunks.forEach((c) => { parts.push(c); len += c.length; });
    });
    let x = "xref\n0 " + (objs.length + 1) + "\n0000000000 65535 f \n";
    offs.forEach((o2) => { x += String(o2).padStart(10, "0") + " 00000 n \n"; });
    x += "trailer\n<< /Size " + (objs.length + 1) + " /Root 1 0 R /Info " + objs.length + " 0 R >>\nstartxref\n" + len + "\n%%EOF\n";
    parts.push(enc.encode(x));
    return cat(...parts);
  }

  const api = { makeKeys, seal, open, certNo, pack, unpack, b32enc, b32dec, qr, pdf, courseHash, privateKey, FIELDS, b64, unb64 };
  root.ASLCert = api;
  if (typeof module !== "undefined" && module.exports) module.exports = api;
})(typeof window !== "undefined" ? window : globalThis);
