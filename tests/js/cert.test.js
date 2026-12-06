// node --test tests/js : 修了証のコード (plugins/course/cert.js) の暗号・中身・QR コード・PDF
"use strict";
const test = require("node:test");
const assert = require("node:assert");
const C = require("../../plugins/course/cert.js");

const fields = { sid: "F25A001X", course: { id: "dsp2026", hash: 0xbeef }, score: { correct: 8, total: 10, pass: 60 },
                 time: "2026-10-23T05:12:00.000Z", tasks: [{ attempts: 1, passed: true, first: true, answered: true }, { attempts: 3, passed: true, first: false, answered: true }],
                 name: "新潟 太郎", duration: 47 };

test("中身を詰めて戻す", () => {
  assert.deepEqual(C.unpack(C.pack(fields)), fields);
  assert.deepEqual(C.unpack(C.pack({ sid: "A1" })), { sid: "A1" });
});

test("base32 (読み間違えやすい文字も読む)", () => {
  const u = Uint8Array.from([0, 1, 2, 250, 255, 7]);
  assert.deepEqual(C.b32dec(C.b32enc(u)), u);
  assert.deepEqual(C.b32dec(C.b32enc(u).toLowerCase().replace(/0/g, "o")), u);
});

test("講師の鍵で暗号化して開く。合言葉・改ざん・違う鍵", async () => {
  const { pub, priv } = await C.makeKeys("合言葉");
  const code = await C.seal(fields, pub);
  assert.match(code, /^ASL1-[0-9A-Z-]+$/);
  const r = await C.open(code, priv, "合言葉");
  assert.ok(r.ok, JSON.stringify(r)); assert.deepEqual(r.fields, fields); assert.match(r.certNo, /^[0-9A-Z]{4}-[0-9A-Z]{4}$/);
  assert.equal((await C.open(code, priv, "ちがう")).error, "passphrase");
  const chars = code.split(""); const i = code.length - 3; chars[i] = chars[i] === "A" ? "B" : "A";
  assert.equal((await C.open(chars.join(""), priv, "合言葉")).error, "tampered");
  const other = await C.makeKeys();
  assert.equal((await C.open(code, other.priv)).error, other.priv.kid === priv.kid ? "tampered" : "key");
  assert.equal((await C.open("xyz", priv, "合言葉")).error, "format");
  const again = await C.seal(fields, pub);
  assert.notEqual(again, code, "毎回違うコード (使い捨ての鍵)");
});

test("項目を減らすとコードが短い", async () => {
  const { pub, priv } = await C.makeKeys();
  const short = await C.seal({ sid: "F25A001X", score: { correct: 8, total: 10, pass: 60 }, time: fields.time }, pub);
  const n = short.replace(/^ASL1-|-/g, "").length;
  assert.ok(n <= 106, n + " 文字: " + short);              // 在籍番号・点数・日時で 65 バイト = 104 文字
  const r = await C.open(short, priv); assert.ok(r.ok); assert.equal(r.fields.sid, "F25A001X");
});

test("QR コードの大きさ (版) と PDF の形", () => {
  const m = C.qr("ASL1-" + "A".repeat(100));
  assert.equal(m.length % 4, 1); assert.ok(m.length >= 21);
  const jpeg = Uint8Array.from([0xff, 0xd8, 0xff, 0xd9]);
  const p = C.pdf({ jpeg, imgW: 1, imgH: 1, qr: m, qrBox: [600, 400, 150], title: "修了証", subject: "ASL1-X" });
  const s = Buffer.from(p).toString("latin1");
  assert.ok(s.startsWith("%PDF-1.4")); assert.ok(s.trim().endsWith("%%EOF"));
  const off = +/startxref\n(\d+)/.exec(s)[1]; assert.equal(s.slice(off, off + 4), "xref");
  const xs = [...s.matchAll(/(\d{10}) 00000 n/g)].map((x) => +x[1]);
  xs.forEach((o, i) => assert.equal(s.slice(o, o + String(i + 1).length + 6), (i + 1) + " 0 obj", "xref の位置 " + (i + 1)));
});
