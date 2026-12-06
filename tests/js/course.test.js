// node --test tests/js : 学習の記録・まとめ・修了証のコード (plugins/course/page.js + cert.js、クイズと組み合わせて)
"use strict";
const test = require("node:test");
const assert = require("node:assert");
const { makeViewer } = require("./miniviewer");
const tick = (ms) => new Promise((r) => setTimeout(r, ms || 0));
// 決まった時間ではなく、ページの仕事 (記録の読み書き・コードの生成) が終わるまで待つ (並んで走ると CPU が混む)
async function settle(v, ms) {
  const t0 = Date.now();
  for (;;) {
    await tick(2);
    if (v.probe("course").idle) { await tick(0); if (v.probe("course").idle) return; }
    if (Date.now() - t0 > (ms || 10000)) throw new Error("ページの仕事が終わらない");
  }
}

const recOf = (st, key) => { const w = JSON.parse(st.getItem(key)); return w && w.body ? JSON.parse(w.body) : w; };
function memoryStorage() { const m = new Map(); return { getItem: (k) => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)), map: m }; }
// 1: 表紙 (@course)、2: 課題 q1 (正解するまで)、3: テスト t1、4: テスト t2、5: まとめ (@summary test=final pass=60)
function timeline(key, conf) {
  const s = (k, n, fx) => ({ k, nSteps: n, fx: fx || {} });
  return { title: "demo", config: Object.assign({ quizLock: true, quizPass: true, courseAskId: "start", certKey: key ? key.spki : "", certKid: key ? key.kid : "",
      certCourse: true, certScore: true, certTime: true, certTasks: true, certDuration: false, certName: false }, conf || {}),
    slides: [
      s(1, 0, { course: [{ kind: "course", id: "dsp2026", title: "ディジタル信号処理", submit: "https://gakumu.example.ac.jp/quiz/1" }] }),
      s(2, 1, { quiz: [{ kind: "quiz", id: "q1", q: "単位は？", choices: ["dB", "%"], answer: 1, from: 1 }] }),
      s(3, 1, { quiz: [{ kind: "quiz", id: "t1", q: "A?", choices: ["a", "b"], answer: 1, from: 1, group: "final" }] }),
      s(4, 1, { quiz: [{ kind: "quiz", id: "t2", q: "B?", choices: ["a", "b"], answer: 2, from: 1, group: "final" }] }),
      s(5, 1, { course: [{ kind: "summary", from: 1, test: "final", pass: 60 }] })] };
}
function fresh() { for (const k of Object.keys(require.cache)) if (k.includes("plugins") && !k.endsWith("cert.js")) delete require.cache[k]; }
async function boot(tl, storage) {
  fresh();
  global.localStorage = storage;
  const v = makeViewer(tl, ["quiz", "course"]);
  global.ASLCert = require("../../plugins/course/cert.js");
  await v.start(); await settle(v);
  return v;
}
async function enter(v, id) {
  const input = v.dom.document.querySelector(".course-input");
  input.value = id;
  v.dom.document.querySelector(".course-btn").click();
  await settle(v);
}

test("在籍番号を入れるまで進めない → 記録 → まとめ → コードを講師の鍵で開く", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const st = memoryStorage();
  const v = await boot(timeline(keys.pub), st);
  assert.ok(v.dom.document.querySelector(".course-panel.login"), "始めに在籍番号");
  v.next(); assert.equal(v.S.slide, 1, "入れるまで進めない");
  await enter(v, "bad id!"); assert.match(v.dom.document.querySelector(".course-msg").textContent, /形が違います/);
  await enter(v, "ｆ２５ａ００１ｘ ");
  assert.equal(v.probe("course").sid, "F25A001X", "全角・小文字でも半角の大文字にそろえる");
  v.next(); v.next(); v.choose(2); v.next(); v.choose(1); v.next();      // q1: 1 回目は間違え、2 回目で正解
  v.next(); v.choose(1); v.next(); v.next(); v.choose(1); v.next();     // t1 正解、t2 不正解
  assert.equal(v.S.slide, 5);
  v.next(); await settle(v);
  const code = v.dom.document.querySelector(".code").textContent;
  assert.match(code, /^ASL1-/);
  assert.match(v.dom.document.querySelector(".course-score .value").textContent, /1 \/ 2 問 正解 \(50 点\)/);
  assert.match(v.dom.document.querySelector(".judge").textContent, /不合格/);
  const r = await C.open(code, keys.priv);
  assert.ok(r.ok);
  assert.equal(r.fields.sid, "F25A001X");
  assert.deepEqual(r.fields.score, { correct: 1, total: 2, pass: 60 });
  assert.equal(r.fields.course.id, "dsp2026");
  assert.deepEqual(r.fields.tasks, [{ attempts: 2, passed: true, first: false, answered: true }]);
  await settle(v);
  const rec = recOf(st, "asl-learning/dsp2026/F25A001X");
  assert.equal(rec.events.filter((e) => e.c != null).length, 4, "答えた 4 回を記録: " + JSON.stringify(rec.events));
  assert.equal(rec.cert.code, code, "コードも覚える (開き直しても同じ)");
});

test("代理モードでまとめのスライドを読み終えると、セリフの後の段階のまとめまで進めて止まる (from を書かないまとめ)", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const tl = timeline(keys.pub, { quizPass: false });
  tl.slides = [tl.slides[0], { k: 2, nSteps: 2, fx: { course: [{ kind: "summary", from: 2 }] } }];   // 段階 1 = セリフの印、2 = まとめ
  const v = await boot(tl, memoryStorage());
  await enter(v, "F25A009X");
  v.next(); v.next(); await settle(v);                     // まとめのスライドの段階 1 (読んでいる途中)
  assert.equal(v.S.slide, 2); assert.equal(v.S.step, 1);
  assert.equal(v.probe("course").summary, "", "セリフの間はまだ出さない");
  const r = await v.ASL.plugins.beforeLeave(v.S.tl.slides[1]);    // 読み終えた (asl-narr.js の afterNarration)
  await settle(v);
  assert.deepEqual(r, { stay: true }, "次のスライドへ行かない・終わらない");
  assert.equal(v.S.step, 2, "まとめの段階へ");
  assert.ok(v.dom.document.querySelector(".course-panel.summary"), "まとめが出る");
  assert.match(v.dom.document.querySelector(".code").textContent, /^ASL1-/);

  // 録画の間は押す人がいないので留まらない: まとめを quizAutoSec 秒 (下限 2 秒) 見せてから次へ (0.46.1)
  const tl2 = timeline(keys.pub, { quizPass: false, quizAutoSec: 1 });
  tl2.slides = [tl2.slides[0], { k: 2, nSteps: 2, fx: { course: [{ kind: "summary", from: 2 }] } }];
  const w = await boot(tl2, memoryStorage());
  await enter(w, "F25A010X");
  w.next(); w.next(); await settle(w);
  w.S.recording = true;
  const t0 = Date.now();
  const r2 = await w.ASL.plugins.beforeLeave(w.S.tl.slides[1]);
  assert.equal(r2, null, "録画の間は次へ進ませる");
  assert.equal(w.S.step, 2, "まとめは見せてから");
  assert.ok(Date.now() - t0 >= 1900, "すぐには進まない (まとめを見せる)");
});

test("開き直すと続きから。同じ在籍番号なら答えも戻る", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const st = memoryStorage();
  let v = await boot(timeline(keys.pub), st);
  await enter(v, "F25A002Y");
  v.next(); v.next(); v.choose(1); v.next(); assert.equal(v.S.slide, 3);
  await settle(v);
  v = await boot(timeline(keys.pub), st);
  assert.equal(v.dom.document.querySelector(".course-input").value, "F25A002Y", "前の在籍番号を入れておく");
  await enter(v, "F25A002Y");
  assert.equal(v.S.slide, 3, "前回の続きから");
  v.goto(2, 1); v.next(); assert.equal(v.S.slide, 3, "正解した課題は止めない");
});

test("［この在籍番号の記録を消して最初から］: 2 回押すと消して在籍番号の画面のまま。1 回目のあと番号を変えたらやり直し。ほかの番号の記録は残す", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const st = memoryStorage();
  let v = await boot(timeline(keys.pub), st);
  await enter(v, "F25A009Z");
  v.next(); v.next(); v.choose(1); v.next(); assert.equal(v.S.slide, 3);
  await settle(v);
  v = await boot(timeline(keys.pub), st);
  await enter(v, "F25A008Y");                                           // ほかの人の記録 (消さない)
  await settle(v);
  v = await boot(timeline(keys.pub), st);
  const doc = v.dom.document;
  const rb = () => doc.querySelector(".course-btn.reset");
  assert.ok(rb(), "在籍番号の画面に［記録を消して最初から］");
  doc.querySelector(".course-input").value = "F25A009Z";
  rb().click(); await settle(v);
  assert.match(rb().textContent, /もう一度押すと F25A009Z の記録を消します/, "1 回目は確かめるだけ");
  assert.ok(doc.querySelector(".course-panel.login"), "まだ始めない");
  assert.equal(recOf(st, "asl-learning/dsp2026/F25A009Z").quiz.frontier, 3, "まだ消さない");
  const input = doc.querySelector(".course-input");
  input.value = "F25A008Y"; input.dispatch("input");
  assert.match(rb().textContent, /記録を消して最初から/, "番号を変えたら 1 回目から");
  input.value = "F25A009Z"; input.dispatch("input");
  rb().click(); rb().click(); await settle(v);
  assert.ok(doc.querySelector(".course-panel.login"), "消しても始めずに在籍番号の画面のまま");
  assert.equal(v.probe("course").sid, "", "まだ在籍番号を決めない");
  assert.match(doc.querySelector(".course-msg").textContent, /F25A009Z の記録を消しました/);
  assert.ok(doc.querySelector(".course-msg").classList.contains("ok"), "知らせ (緑)");
  assert.match(rb().textContent, /記録を消して最初から/, "ボタンは 1 回目に戻す");
  assert.equal(recOf(st, "asl-learning/dsp2026/F25A009Z"), null, "記録は消えている");
  doc.querySelector(".course-btn.primary").click(); await settle(v);
  assert.equal(v.probe("course").sid, "F25A009Z", "［始める］で始める");
  assert.equal(v.S.slide, 1, "続きからではなく最初から");
  const rec = recOf(st, "asl-learning/dsp2026/F25A009Z");
  assert.ok(rec && !rec.quiz && rec.events.length === 0, "新しい記録: " + JSON.stringify(rec));
  assert.ok(recOf(st, "asl-learning/dsp2026/F25A008Y"), "ほかの番号の記録は残す");
  v.next(); v.next(); assert.equal(v.S.slide, 2, "答えた課題も戻らない (また答える)");
});

test("在籍番号を 2 回入れる (courseConfirmId): 違えば始めない、同じなら始める。確認の欄は前回の番号を入れない", async () => {
  const st = memoryStorage();
  let v = await boot(timeline(null, { courseConfirmId: true }), st);
  const doc = v.dom.document;
  const two = (a, b) => { const f = doc.querySelectorAll(".course-input"); f[0].value = a; f[1].value = b; doc.querySelector(".course-btn").click(); };
  assert.equal(doc.querySelectorAll(".course-input").length, 2, "欄が 2 つ");
  two("F25A003Z", "F25A008Z"); await settle(v);
  assert.match(doc.querySelector(".course-msg").textContent, /1 回目と 2 回目/);
  assert.equal(v.probe("course").sid, "", "違えば始めない");
  two("F25A003Z", "ｆ２５ａ００３ｚ"); await settle(v);
  assert.equal(v.probe("course").sid, "F25A003Z", "全角・小文字でも同じ番号なら始める");
  v = await boot(timeline(null, { courseConfirmId: true }), st);
  const f = v.dom.document.querySelectorAll(".course-input");
  assert.equal(f[0].value, "F25A003Z", "1 つ目は前の在籍番号");
  assert.equal(f[1].value, "", "確認の欄は空");
  v = await boot(timeline(null), memoryStorage());
  assert.equal(v.dom.document.querySelectorAll(".course-input").length, 1, "既定は 1 つ");
});

test("鍵が無ければコードを作らない。入れる項目を減らすと短い", async () => {
  let v = await boot(timeline(null), memoryStorage());
  await enter(v, "A1");
  for (let i = 0; i < 12; i++) { v.next(); const c = v.dom.document.querySelectorAll(".quiz-choice")[0]; if (c && !c.disabled) c.click(); }
  await settle(v);
  assert.equal(v.S.slide, 5);
  assert.match(v.dom.document.querySelector(".course-code .warn").textContent, /鍵が資料に入っていない/);
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  v = await boot(timeline(keys.pub, { certCourse: false, certTasks: false, certSeen: false }), memoryStorage());
  await enter(v, "A1");
  for (let i = 0; i < 12; i++) { v.next(); const c = v.dom.document.querySelectorAll(".quiz-choice")[0]; if (c && !c.disabled) c.click(); }
  await settle(v);
  const r = await C.open(v.probe("course").code, keys.priv);
  assert.deepEqual(Object.keys(r.fields).sort(), ["score", "sid", "time"]);
});

test("@course があれば、正解の設定が無くても先へ飛べない。最後まで見るとコードに見た枚数", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const v = await boot(timeline(keys.pub, { quizPass: false }), memoryStorage());
  await enter(v, "A1");
  v.goto(5, 1); assert.equal(v.S.slide, 1, "まとめへ飛べない");
  for (let i = 0; i < 12; i++) { v.next(); const c = v.dom.document.querySelectorAll(".quiz-choice")[0]; if (c && !c.disabled) c.click(); }
  await settle(v);
  const r = await C.open(v.probe("course").code, keys.priv);
  assert.deepEqual(r.fields.seen, { seen: 4, total: 4 }, "まとめより前の 4 枚");
});

test("順に見る設定を切って飛ぶと、見ていないスライドを示してコードを出さない", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const v = await boot(timeline(keys.pub, { quizPass: false, courseInOrder: false }), memoryStorage());
  await enter(v, "A1");
  v.goto(5, 1); await settle(v);
  assert.equal(v.S.slide, 5);
  assert.equal(v.dom.document.querySelector(".course-code .code"), null, "コードを出さない");
  assert.match(v.dom.document.querySelector(".course-code").textContent, /まだ見ていないスライドがあります: 2, 3, 4/);
  assert.match(v.dom.document.querySelector(".course-code").textContent, /まだ正解していない課題があります: 2, 3, 4/);
});

test("1 枚を見る時間の下限: たつまで次のスライドへ進めない (段階は送れる)", async () => {
  const v = await boot(timeline(null, { courseMinSec: 0.15 }), memoryStorage());
  await enter(v, "A1");
  v.next(); assert.equal(v.S.slide, 1, "すぐには進めない");
  assert.ok(v.ASL.flashes.some((f) => /秒で次へ進めます/.test(f)));
  await tick(200);
  v.next(); assert.equal(v.S.slide, 2);
  v.next(); assert.equal(v.S.step, 1, "段階は送れる");
  v.goto(1, 0); v.next(); assert.equal(v.S.slide, 2, "見たスライドは待たない");
});

test("在籍番号をまとめで聞く: それまでの記録をその在籍番号に移す", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const st = memoryStorage();
  const v = await boot(timeline(keys.pub, { courseAskId: "summary" }), st);
  assert.equal(v.dom.document.querySelector(".course-panel.login"), null, "始めには聞かない");
  for (let i = 0; i < 12; i++) { v.next(); const c = v.dom.document.querySelectorAll(".quiz-choice")[0]; if (c && !c.disabled) c.click(); }
  await settle(v);
  assert.equal(v.S.slide, 5);
  assert.ok(st.getItem("asl-learning/dsp2026/_anon"), "在籍番号なしで記録");
  await enter(v, "F25A009Q");
  await settle(v);
  const r = await C.open(v.probe("course").code, keys.priv);
  assert.equal(r.fields.sid, "F25A009Q");
  await settle(v);
  const rec = recOf(st, "asl-learning/dsp2026/F25A009Q");
  assert.equal(rec.events.filter((e) => e.c != null).length, 3, "q1・t1・t2 の答え");
  assert.equal(st.getItem("asl-learning/dsp2026/_anon"), "null", "在籍番号なしの記録は消す");
});

test("保存した記録を書き換えると使わない (最初から)", async () => {
  const st = memoryStorage();
  let v = await boot(timeline(null), st);
  await enter(v, "F25A003Z");
  v.next(); v.next(); v.choose(1); v.next(); assert.equal(v.S.slide, 3);
  await settle(v);
  const key = "asl-learning/dsp2026/F25A003Z", w = JSON.parse(st.getItem(key));
  const rec = JSON.parse(w.body); rec.seen = { 1: 1, 2: 1, 3: 1, 4: 1 }; rec.quiz.frontier = 5;
  st.setItem(key, JSON.stringify(Object.assign(w, { body: JSON.stringify(rec) })));
  v = await boot(timeline(null), st);
  await enter(v, "F25A003Z");
  assert.equal(v.S.slide, 1, "書き換えた記録では続きから始めない");
  assert.ok(v.ASL.flashes.some((f) => /書き換えられていた/.test(f)));
  st.setItem(key, JSON.stringify({ v: 1, events: [], seen: { 1: 1, 2: 1, 3: 1, 4: 1 }, quiz: { frontier: 5 } }));   // 印の無い記録も
  v = await boot(timeline(null), st);
  await enter(v, "F25A003Z");
  assert.equal(v.S.slide, 1);
  assert.equal(v.ASL.course, undefined, "記録はページの外から見えない");
});

test("終わり: 最後のスライドで → は「これで終わりです」、［終了する］はコードを出したか一度だけ確かめて終わりの画面", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const tl = timeline(keys.pub);
  tl.slides.push({ k: 6, nSteps: 0, fx: {} });                                       // 6 枚目は解説だけ (ふつうの順では飛ばす)
  tl.slides[1].fx.quiz[0].explain = "slide:6";
  const v = await boot(tl, memoryStorage());
  await enter(v, "A1");
  for (let i = 0; i < 12; i++) { v.next(); const c = v.dom.document.querySelectorAll(".quiz-choice")[0]; if (c && !c.disabled) c.click(); }
  await settle(v);
  assert.equal(v.S.slide, 5);
  v.ASL.flashes.length = 0;
  v.next(); assert.equal(v.S.slide, 5);
  assert.ok(v.ASL.flashes.some((f) => /これで終わりです/.test(f)), "最後と知らせる: " + v.ASL.flashes.join(" / "));
  const fin = () => [...v.dom.document.querySelectorAll(".course-btn")].find((b) => /終了する/.test(b.textContent));
  fin().click();
  assert.ok(v.dom.document.querySelector(".course-confirm"), "コードをまだ出していないので確かめる");
  assert.ok(!v.probe("course").ended);
  [...v.dom.document.querySelectorAll(".course-btn")].find((b) => /提出した/.test(b.textContent)).click();
  assert.ok(v.probe("course").ended);
  assert.ok(v.dom.document.querySelector(".course-panel.end"), "終わりの画面");
  assert.ok(v.sent.some((m) => m.plugin === "course" && m.name === "finish"), "MATLAB には finish (窓を閉じる)");
  v.goto(4, 0); v.next(); assert.equal(v.S.slide, 5, "終わったら動かない");
  [...v.dom.document.querySelectorAll(".course-btn")].find((b) => /資料に戻る/.test(b.textContent)).click();
  assert.ok(!v.probe("course").ended);
});

test("まとめの後にスライドがあるとき: ［終了する］で閉じずに次のスライドへ。読み終えても → でも閉じず、右上の［閉じる］で終わりの画面", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const tl = timeline(keys.pub, { quizPass: false });
  tl.slides = [tl.slides[0], { k: 2, nSteps: 1, fx: { course: [{ kind: "summary", from: 1 }] } }, { k: 3, nSteps: 1, fx: {} }];   // 3 枚目 = 演習課題の案内
  const v = await boot(tl, memoryStorage());
  await enter(v, "F25A010X");
  v.next(); v.next(); await settle(v);
  assert.equal(v.S.slide, 2); assert.ok(v.dom.document.querySelector(".course-panel.summary"));
  const btn = (re) => [...v.dom.document.querySelectorAll(".course-btn")].find((b) => re.test(b.textContent));
  btn(/終了する/).click(); btn(/提出した/).click();
  assert.equal(v.S.slide, 3, "次のスライドへ");
  const done = () => v.sent.some((m) => m.plugin === "course" && m.name === "finish");
  assert.ok(!v.probe("course").ended && !done(), "まだ閉じない");
  assert.ok(v.dom.document.querySelector(".course-panel.closer"), "右上に［閉じる］");
  const r = await v.ASL.plugins.beforeLeave(v.S.tl.slides[2]);           // 読み終えた
  assert.equal(r, null); assert.ok(!v.probe("course").ended && !done(), "読み終えても閉じない");
  v.ASL.flashes.length = 0; v.next(); v.next();
  assert.equal(v.S.slide, 3); assert.ok(!v.probe("course").ended && !done(), "→ でも閉じない");
  assert.ok(v.ASL.flashes.some((f) => /閉じる/.test(f)), "［閉じる］を知らせる: " + v.ASL.flashes.join(" / "));
  btn(/閉じる/).click();
  assert.ok(v.probe("course").ended, "［閉じる］で終わる");
  assert.ok(v.dom.document.querySelector(".course-panel.end"), "終わりの画面");
  assert.ok(done(), "MATLAB には finish (窓を閉じる)");
});

test("まとめテストを提出先で受けるとき (@summary に test= が無い): 案内と［提出先を開く］を目立たせる", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const tl = timeline(keys.pub, { certScore: false });
  delete tl.slides[4].fx.course[0].test;
  const v = await boot(tl, memoryStorage());
  await enter(v, "A1");
  for (let i = 0; i < 12; i++) { v.next(); const c = v.dom.document.querySelectorAll(".quiz-choice")[0]; if (c && !c.disabled) c.click(); }
  await settle(v);
  assert.match(v.dom.document.querySelector(".course-next").textContent, /まとめテストは学務情報システムの小テストで受けてください/);
  assert.equal(v.dom.document.querySelector(".course-score"), null);
  const open = [...v.dom.document.querySelectorAll(".course-btn")].find((b) => /提出先を開く/.test(b.textContent));
  assert.ok(open.classList.contains("primary"));
  assert.match(v.dom.document.querySelector(".course-next").textContent, /学務情報システムの小テスト/);
  const r = await C.open(v.probe("course").code, keys.priv);
  assert.equal(r.fields.score, undefined, "手元の点数はコードに入れない");
});

test("提出先の名前 (courseSubmitName): まとめの案内とコードの説明に出す (Teams の課題など)", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const tl = timeline(keys.pub, { certScore: false, courseSubmitName: "Teams の課題の小テスト" });
  delete tl.slides[4].fx.course[0].test;
  const v = await boot(tl, memoryStorage());
  await enter(v, "A1");
  for (let i = 0; i < 12; i++) { v.next(); const c = v.dom.document.querySelectorAll(".quiz-choice")[0]; if (c && !c.disabled) c.click(); }
  await settle(v);
  const all = v.dom.document.body.textContent;
  assert.match(all, /まとめテストはTeams の課題の小テストで受けてください/);
  assert.match(all, /コードをコピーして、Teams の課題の小テストに貼り付けてください/);
  assert.doesNotMatch(all, /学務情報システム/);
  assert.match(all, /提出先を開く/, "提出先の URL があれば手順に［提出先を開く］");
});

test("提出先の URL が無いとき: 手順に［提出先を開く］を出さない (ボタンも出ない)", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const tl = timeline(keys.pub, { certScore: false, courseSubmitName: "別に指示する提出先" });
  delete tl.slides[4].fx.course[0].test;
  delete tl.slides[0].fx.course[0].submit;
  const v = await boot(tl, memoryStorage());
  await enter(v, "A1");
  for (let i = 0; i < 12; i++) { v.next(); const c = v.dom.document.querySelectorAll(".quiz-choice")[0]; if (c && !c.disabled) c.click(); }
  await settle(v);
  const all = v.dom.document.body.textContent;
  assert.match(all, /まとめテストは別に指示する提出先で受けてください/);
  assert.match(all, /コードをコピーして、別に指示する提出先に貼り付けてください/);
  assert.doesNotMatch(all, /提出先を開く/);
});

test("修了証を控えの PDF でメールに添付して提出 (courseSubmitHow=pdf、0.40.0): 案内・ボタンの並び・終わりの確認が PDF 向け", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const tl = timeline(keys.pub, { certScore: false, courseSubmitHow: "pdf", courseSubmitName: "講師のアドレス宛てのメール" });
  delete tl.slides[4].fx.course[0].test;
  const v = await boot(tl, memoryStorage());
  await enter(v, "A1");
  for (let i = 0; i < 12; i++) { v.next(); const c = v.dom.document.querySelectorAll(".quiz-choice")[0]; if (c && !c.disabled) c.click(); }
  await settle(v);
  const all = v.dom.document.body.textContent;
  assert.match(all, /修了証は、控えの PDF を講師のアドレス宛てのメールに添付して提出してください/);
  assert.match(all, /保存した PDF を、講師のアドレス宛てのメールに添付して送る/);
  assert.doesNotMatch(all, /小テスト|提出先を開く/, "小テストに貼る手順・［提出先を開く］は出さない");
  const btns = [...v.dom.document.querySelectorAll(".course-acts .course-btn")];
  assert.match(btns[0].textContent, /控えの PDF を保存/); assert.ok(btns[0].classList.contains("primary"));
  btns.find((b) => /終了する/.test(b.textContent)).click();
  assert.match(v.dom.document.body.textContent, /修了証の PDF を提出しましたか/);
});

test("提出の仕方が PDF で提出先の名前が空なら「講師宛てのメール」", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const tl = timeline(keys.pub, { certScore: false, courseSubmitHow: "pdf" });
  delete tl.slides[4].fx.course[0].test;
  const v = await boot(tl, memoryStorage());
  await enter(v, "A1");
  for (let i = 0; i < 12; i++) { v.next(); const c = v.dom.document.querySelectorAll(".quiz-choice")[0]; if (c && !c.disabled) c.click(); }
  await settle(v);
  assert.match(v.dom.document.body.textContent, /講師宛てのメールに添付/);
});

test("デモ (courseDemoId・quizDemoAnswer): 在籍番号を自動で打ち、代理モードのクイズは正しい選択肢を自動で選んでコードが出る", async () => {
  const C = require("../../plugins/course/cert.js");
  const keys = await C.makeKeys();
  const st = memoryStorage();
  const v = await boot(timeline(keys.pub, { courseAskId: "summary", courseDemoId: "DEMO-0001", quizDemoAnswer: true, quizAutoSec: 0.2 }), st);
  for (let k = 1; k < 5; k++) {                   // 代理モードの「読み終えたら」と同じ: スライドを離れる前のクイズを待つ
    const sl = v.S.tl.slides[k - 1];
    const r = await v.ASL.plugins.beforeLeave(sl);
    assert.notEqual(r && r.stay, true);
    v.goto(k + 1, 0);
  }
  const res = v.probe("quiz").results;
  assert.deepEqual(["q1", "t1", "t2"].map((q) => res[q] && res[q].correct), [true, true, true], "正しい選択肢を自動で選ぶ");
  v.next(); await settle(v);
  const input = v.dom.document.querySelector(".course-input");
  assert.ok(input, "まとめで在籍番号の欄");
  for (let i = 0; i < 60 && !v.probe("course").code; i++) { await tick(100); await settle(v); }
  assert.equal(v.probe("course").sid, "DEMO-0001", "ダミーの在籍番号を自動で打って始める");
  const r = await C.open(v.probe("course").code, keys.priv);
  assert.equal(r.fields.sid, "DEMO-0001");
});
