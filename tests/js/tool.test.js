// node --test tests/js : 講師の集計 (plugins/course/tool.js) の表の読み方と照らし合わせ
"use strict";
const test = require("node:test");
const assert = require("node:assert");
global.ASLCert = require("../../plugins/course/cert.js");
const T = require("../../plugins/course/tool.js");

test("貼り付け (タブ区切り)・CSV (引用符) を読む", () => {
  assert.deepEqual(T.parseText("a\tb\n\"x\ty\"\tc\r\n\n"), [["a", "b"], ["x\ty", "c"], [""]], "空の行も残す (行の番号 = ファイルの行)");
  assert.deepEqual(T.parseText('﻿ID,"名前, 氏",code\n1,"a ""b""",ASL1-X'), [["ID", "名前, 氏", "code"], ["1", 'a "b"', "ASL1-X"]]);
});

test("見出しから在籍番号・氏名・解答日時の列を見つけ、コードの行だけを拾う", () => {
  const code = "ASL1-" + "ABCDE-".repeat(6) + "FG";
  const rows = [["学生所属", "在籍番号", "学生氏名", "解答日時", "回答"], ["架空", "F25A001X", "新潟 太郎", "2026/10/23 14:05", code], ["架空", "F25A002Y", "", "", "空"]];
  const s = T.submissions(rows);
  assert.equal(s.length, 1);
  assert.deepEqual(s[0], { row: 2, code, sidListed: "F25A001X", name: "新潟 太郎", when: "2026/10/23 14:05", serverScore: "", serverCorrect: "" });
  assert.equal(T.submissions([[code + " "]])[0].code, code, "見出しが無くても");
});

test("開いて照らし合わせ、CSV にする", async () => {
  const { pub, priv } = await ASLCert.makeKeys();
  const a = await ASLCert.seal({ sid: "F25A001X", score: { correct: 7, total: 10, pass: 60 } }, pub);
  const subs = [{ row: 2, code: a, sidListed: "ｆ２５ａ００１ｘ" }, { row: 3, code: a, sidListed: "F25A009Z" }];   // 回答の在籍番号が全角・小文字でも一致
  const r = await T.openAll(subs, priv);
  assert.deepEqual(r.rows.map((x) => x.account), ["match", "check"]);
  assert.deepEqual(r.rows[1].notes, ["sameCodeOthers", "sameSid"]);
  const csv = T.toCsv(r.rows).split("\r\n");
  assert.ok(csv[0].includes("sid,account")); assert.ok(csv[1].includes("F25A001X,match"));
  assert.equal((await T.openAll(subs, { type: "asl-cert-private-key", kid: "0000", enc: { salt: "", iv: "", data: "" } }, "")).error, "passphrase");
});

test("学習の時間がずっと短い・コードの日時が提出より後に印", async () => {
  const { pub, priv } = await ASLCert.makeKeys();
  const subs = [];
  for (const [i, d] of [40, 45, 50, 42, 38, 5].entries()) {
    const code = await ASLCert.seal({ sid: "S" + i, duration: d, time: "2026-10-23T05:00:00.000Z" }, pub);
    subs.push({ row: i + 2, code, sidListed: "S" + i, when: i === 0 ? "2026/10/23 13:00" : "2030/01/01 00:00" });
  }
  const r = await T.openAll(subs, priv);
  assert.deepEqual(r.rows.map((x) => x.notes.includes("shortTime")), [false, false, false, false, false, true]);
  const t0 = new Date(2026, 9, 23, 13, 0).getTime(), codeT = Date.parse("2026-10-23T05:00:00.000Z");
  assert.equal(r.rows[0].notes.includes("timeAfter"), codeT > t0 + 600000, "この PC の時間帯で比べる");
  assert.ok(!r.rows[1].notes.includes("timeAfter"));
});

test("学務情報システムの小テストの CSV (Shift_JIS・見出しは 3 行目・引用符つき) を読み、在籍番号の列で照らし合わせる", async () => {
  const fs = require("fs"), path = require("path");
  const { pub, priv } = await ASLCert.makeKeys();
  const code = await ASLCert.seal({ sid: "T26A001", time: "2026-10-08T12:40:00.000Z" }, pub);
  let bytes = fs.readFileSync(path.join(__dirname, "fixtures", "school_quiz_sjis.csv"));
  bytes = Buffer.from(bytes.toString("latin1").split("{CODE1}").join(code), "latin1");     // ASCII の所だけ置き換える (Shift_JIS のまま)
  const text = T.decode(bytes);
  assert.ok(text.includes("在籍番号") && text.includes("新潟 一郎"), "Shift_JIS と分かる");
  const subs = T.submissions(T.parseText(text));
  assert.equal(subs.length, 2, "未提出の行は拾わない");
  assert.deepEqual(subs.map((x) => [x.row, x.sidListed, x.name, x.when]), [[4, "T26A001", "新潟 一郎", "2026/10/8 21:46"], [5, "T26A002", "新潟 二郎", "2026/10/9 9:05"]]);
  assert.deepEqual(subs.map((x) => [x.serverScore, x.serverCorrect]), [["8", "4"], ["", ""]], "提出先が採点した点数・正解数");
  const r = await T.openAll(subs, priv);
  assert.deepEqual(r.rows.map((x) => [x.status, x.sid, x.account]), [["ok", "T26A001", "match"], ["ok", "T26A001", "check"]], "人のコードを写した 2 人目は要確認");
  assert.ok(r.rows[1].notes.includes("sameCodeOthers"));
  assert.equal(T.decode(new TextEncoder().encode("在籍番号")), "在籍番号", "UTF-8 はそのまま");
});
