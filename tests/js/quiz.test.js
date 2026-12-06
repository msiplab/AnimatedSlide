// node --test tests/js : クイズの「正解するまで進めない」・解説 → もう一度・先へ飛ばない (plugins/quiz/page.js)
"use strict";
const test = require("node:test");
const assert = require("node:assert");
const { makeViewer } = require("./miniviewer");

// 1: 表紙、2: クイズ q1 (段階 1 で出す。間違えたら 5 の解説)、3: 本文、4: クイズ q2 (解説なし)、5: 解説、6: 最後
function timeline(conf) {
  const s = (k, n, quiz) => ({ k, nSteps: n, fx: quiz ? { quiz } : {} });
  return { config: Object.assign({ quizLock: true }, conf || {}), slides: [
    s(1, 0), s(2, 1, [{ kind: "quiz", id: "q1", q: "単位は？", choices: ["dB", "%", "秒"], answer: 1, from: 1, explain: "slide:5" }]),
    s(3, 0), s(4, 1, [{ kind: "quiz", id: "q2", q: "正しいのは？", choices: ["A", "B"], answer: 2, from: 1 }]), s(5, 0), s(6, 0)] };
}
function fresh() { for (const k of Object.keys(require.cache)) if (k.includes("plugins")) delete require.cache[k]; }

test("答えれば進める (今までどおり。間違えても正解を見せて進む)", async () => {
  fresh(); const v = makeViewer(timeline(), ["quiz"]); await v.start();
  v.next(); assert.equal(v.S.slide, 2); v.next(); assert.equal(v.S.step, 1);
  v.next(); assert.equal(v.S.slide, 2, "答えるまで進めない");
  v.choose(2); assert.match(v.panel().querySelector(".quiz-msg").textContent, /正解は 1/);
  v.next(); assert.equal(v.S.slide, 3);
  v.next(); v.next(); v.choose(1); v.next(); assert.equal(v.S.slide, 6, "解説のスライド 5 はふつうの順では飛ばす");
});

test("正解するまで進めない: 間違えたら解説を見て、もう一度", async () => {
  fresh(); const v = makeViewer(timeline({ quizPass: true }), ["quiz"]); await v.start();
  const evs = []; v.ASL.quiz.on((e) => evs.push(e));
  v.next(); v.next(); v.choose(2);
  const msg = v.panel().querySelector(".quiz-msg").textContent;
  assert.match(msg, /もう一度/); assert.doesNotMatch(msg, /正解は/, "正解は見せない");
  assert.equal(v.act().textContent, "📖 解説を見る");
  v.next(); assert.equal(v.S.slide, 5, "次へで解説へ");
  v.next(); assert.equal(v.S.slide, 2, "解説の後はクイズへ戻る"); assert.equal(v.S.step, 1);
  assert.equal(v.probe("quiz").results.q1, undefined, "答える前に戻る");
  v.choose(1); assert.match(v.panel().querySelector(".quiz-msg").textContent, /正解/);
  v.next(); assert.equal(v.S.slide, 3);
  assert.deepEqual(evs.filter((e) => e.type === "answer").map((e) => [e.attempt, e.correct]), [[1, false], [2, true]]);
  assert.ok(evs.some((e) => e.type === "explain"));
});

test("解説のないクイズは［もう一度］", async () => {
  fresh(); const v = makeViewer(timeline({ quizPass: true }), ["quiz"]); await v.start();
  v.next(); v.next(); v.choose(1); v.next(); v.next(); v.next();
  assert.equal(v.S.slide, 4); assert.equal(v.S.step, 1);
  v.choose(1); assert.equal(v.act().textContent, "↻ もう一度");
  v.act().click(); assert.ok(!v.panel().querySelector(".quiz-choice").disabled, "選び直せる");
  v.choose(2); v.next(); assert.equal(v.S.slide, 6);
});

test("先のスライドへ飛べない (行ったことのある所と解説へは行ける)", async () => {
  fresh(); const v = makeViewer(timeline({ quizPass: true }), ["quiz"]); await v.start();
  v.goto(6, 0); assert.equal(v.S.slide, 1, "最後へ飛べない");
  v.next(); v.goto(4, 0); assert.equal(v.S.slide, 2);
  v.next(); v.choose(1); v.next(); v.next(); assert.equal(v.S.slide, 4);
  v.goto(1, 0); assert.equal(v.S.slide, 1, "戻るのはよい");
  v.goto(4, 0); assert.equal(v.S.slide, 4, "行ったことのある所へは飛べる");
  assert.ok(v.ASL.flashes.some((f) => /課題を解いてから/.test(f)));
});

test("テストの問題 (group=) はやり直さず、正誤を見せない", async () => {
  fresh();
  const tl = timeline({ quizPass: true });
  tl.slides[3].fx.quiz[0].group = "final";
  const v = makeViewer(tl, ["quiz"]); await v.start();
  v.next(); v.next(); v.choose(1); v.next(); v.next(); v.next();
  v.choose(1);
  assert.equal(v.panel().querySelector(".quiz-msg").textContent, "回答しました");
  assert.equal(v.act(), null);
  v.next(); assert.equal(v.S.slide, 6);
});

test("記録から戻す (正解した課題と、進んだ所)", async () => {
  fresh(); const v = makeViewer(timeline({ quizPass: true }), ["quiz"]); await v.start();
  v.ASL.quiz.claim().restore({ res: { q1: { choice: 1, correct: true }, q2: { choice: 1, correct: false } }, att: { q1: 1, q2: 1 }, passed: { q1: true }, frontier: 4 });
  v.goto(4, 1); assert.equal(v.S.slide, 4);
  assert.equal(v.probe("quiz").results.q2, undefined, "間違えたままのものは答える前に戻す");
  v.goto(2, 1); v.next(); assert.equal(v.S.slide, 3, "正解したクイズは止めない");
});

test("ASL.quiz は見るだけ: 答えを足せない、戻す窓口は 1 度だけ", async () => {
  fresh(); const v = makeViewer(timeline({ quizPass: true }), ["quiz"]); await v.start();
  const h = v.ASL.quiz.claim();
  assert.ok(h && h.restore); assert.equal(v.ASL.quiz.claim(), null, "2 度目は渡さない");
  v.ASL.quiz.passed.q1 = true; v.ASL.quiz.res.q1 = { choice: 1, correct: true };
  v.next(); v.next(); v.next(); assert.equal(v.S.slide, 2, "写しを書き換えても進めない");
  assert.throws(() => { "use strict"; v.ASL.quiz.on = null; });
});

test("選択肢の並びを学生ごとに変える (答えと記録は元の番号)", async () => {
  fresh(); const v = makeViewer(timeline({ quizShuffle: true }), ["quiz"]); await v.start();
  const h = v.ASL.quiz.claim();
  const shown = (seed) => { h.setSeed(seed); v.goto(1, 0); v.S.started = false; v.goto(2, 1); return [...v.dom.document.querySelectorAll(".quiz-choice")].map((b) => b.lastChild.textContent).join(","); };
  const orders = new Set(["s1", "s2", "s3", "s4", "s5", "s6"].map(shown));
  assert.ok(orders.size > 1, "種で並びが変わる: " + [...orders].join(" / "));
  assert.equal(shown("s1"), shown("s1"), "同じ種なら同じ並び");
  const evs = []; v.ASL.quiz.on((e) => evs.push(e));
  const btns = [...v.dom.document.querySelectorAll(".quiz-choice")];
  const pos = btns.findIndex((b) => b.lastChild.textContent === "dB");
  btns[pos].click();
  assert.equal(evs[0].choice, 1); assert.equal(evs[0].correct, true, "見せる位置によらず元の番号で判定");
  assert.equal(btns[pos].querySelector(".num").textContent, String(pos + 1), "番号は見せている順");
});

test("正解・不正解の効果音 (quizSound): 正解は 2 音の正弦波、違えば矩形波。オフなら鳴らさない", async () => {
  const made = [];
  class FakeAC {
    constructor() { this.currentTime = 0; this.state = "running"; this.destination = {}; }
    createOscillator() { const o = { type: "", frequency: {}, connect() {}, start() {}, stop() {} }; made.push(o); return o; }
    createGain() { return { gain: { setValueAtTime() {}, linearRampToValueAtTime() {}, exponentialRampToValueAtTime() {} }, connect() {} }; }
  }
  const withAudio = (tl) => { const v = makeViewer(tl, ["quiz"]); global.window.AudioContext = FakeAC; return v; };
  try {
    fresh(); let v = withAudio(timeline()); await v.start();
    v.next(); v.next(); v.choose(1);
    assert.deepEqual(made.map((o) => o.type), ["sine", "sine"], "正解");
    v.next(); v.next(); v.next(); v.choose(1);
    assert.deepEqual(made.slice(2).map((o) => o.type), ["square", "square"], "不正解");
    made.length = 0;
    fresh(); v = withAudio(timeline({ quizSound: false })); await v.start();
    v.next(); v.next(); v.choose(1);
    assert.equal(made.length, 0, "オフ");
  } finally { if (global.window) delete global.window.AudioContext; }
});

test("代理モードでも答えるまで待つ (quizAutoWait): 秒数が過ぎても答えを見せず、答えたら (間違いでも) 進む。録画の間は待たない (0.37.0)", async () => {
  const tick = (ms) => new Promise((r) => setTimeout(r, ms));
  fresh(); const v = makeViewer(timeline({ quizAutoSec: 1, quizAutoWait: true }), ["quiz"]); await v.start();
  v.goto(2, 0);
  let done = null; v.ASL.plugins.beforeLeave(v.S.tl.slides[1]).then((r) => { done = r || "done"; });
  await tick(1600);
  assert.equal(v.probe("quiz").shown, "q1", "問題を出している");
  assert.equal(Object.keys(v.probe("quiz").results).length, 0, "1 秒を過ぎても答えを見せない");
  assert.equal(done, null, "答えるまで止まっている");
  v.choose(2);                                                      // 間違えても進む (正解するまでではない)
  await tick(2900);
  assert.notEqual(done, null, "答えたら進む");
  assert.equal(v.probe("quiz").results.q1.correct, false);

  fresh(); const w = makeViewer(timeline({ quizAutoSec: 1, quizAutoWait: true }), ["quiz"]); await w.start();
  w.S.recording = true; w.goto(2, 0);
  let done2 = null; w.ASL.plugins.beforeLeave(w.S.tl.slides[1]).then((r) => { done2 = r || "done"; });
  await tick(1500);
  assert.ok(w.probe("quiz").results.q1 && w.probe("quiz").results.q1.auto !== false, "録画の間は秒数で答えを見せる");
  await tick(2900);
  assert.notEqual(done2, null, "録画の間は待たずに進む");
});

test("right= / wrong= の説明をパネルの中にも出す (吹き出しはパネルの裏に隠れることがある。0.38.0)", async () => {
  fresh();
  const tl = { config: { quizLock: true }, slides: [
    { k: 1, nSteps: 1, fx: { quiz: [{ kind: "quiz", id: "q1", q: "単位は？", choices: ["dB", "%"], answer: 1, from: 1, right: "dB はデシベル", wrong: "比の対数だよ" }] } },
    { k: 2, nSteps: 0, fx: {} }] };
  const v = makeViewer(tl, ["quiz"]); await v.start();
  v.next(); assert.equal(v.panel().querySelector(".quiz-note").textContent, "", "答える前は空");
  v.choose(2); assert.equal(v.panel().querySelector(".quiz-note").textContent, "比の対数だよ");
  fresh(); const v2 = makeViewer(tl, ["quiz"]); await v2.start();
  v2.next(); v2.choose(1); assert.equal(v2.panel().querySelector(".quiz-note").textContent, "dB はデシベル");
});

test("quizNote オフ: 説明は吹き出しだけ (パネルに同じ文を二度出さない)。キャラクターが反応しないときはパネルに出す", async () => {
  const tl = (conf) => ({ config: Object.assign({ quizLock: true }, conf), slides: [
    { k: 1, nSteps: 1, fx: { quiz: [{ kind: "quiz", id: "q1", q: "単位は？", choices: ["dB", "%"], answer: 1, from: 1, right: "dB はデシベル", wrong: "比の対数だよ" }] } },
    { k: 2, nSteps: 0, fx: {} }] });
  fresh(); const v = makeViewer(tl({ quizNote: false }), ["quiz"]); await v.start();
  const said = []; v.ASL.onAct = () => {}; v.ASL.onSay = (o) => said.push(o.text);
  v.next(); v.choose(1);
  assert.equal(v.panel().querySelector(".quiz-note").textContent, "", "パネルには出さない");
  assert.deepEqual(said, ["dB はデシベル"], "吹き出しで言う");
  fresh(); const w = makeViewer(tl({ quizNote: false, quizReact: false }), ["quiz"]); await w.start();
  w.ASL.onAct = () => {}; w.ASL.onSay = () => {};
  w.next(); w.choose(2);
  assert.equal(w.panel().querySelector(".quiz-note").textContent, "比の対数だよ", "反応しないならパネルに出す");
});

test("スライドの一覧から飛べる上限 (onReach。0.46.0): 正解するまで進めないときは行ったことのある所まで", async () => {
  fresh(); let v = makeViewer(timeline({ quizPass: true }), ["quiz"]); await v.start();
  assert.equal(v.ASL.plugins.reach(), 1, "始めは 1 枚目まで");
  v.next(); v.next();                                   // 2 枚目のクイズが出た
  assert.equal(v.ASL.plugins.reach(), 2, "答えを待つ間は今のスライドまで");
  v.choose(2); assert.equal(v.ASL.plugins.reach(), 2, "間違えても先へは行けない");
  v.goto(6, 0); assert.equal(v.S.slide, 2, "goto でも関門が止める (一覧は goto で動く)");
  v.next(); v.next(); v.next();                         // 解説 5 → クイズへ戻る
  assert.equal(v.S.slide, 2); v.choose(1); v.next(); assert.equal(v.S.slide, 3);
  assert.equal(v.ASL.plugins.reach(), 3, "正解して進んだ所まで");
  v.goto(1, 0); assert.equal(v.ASL.plugins.reach(), 3, "戻っても、行ったことのある所までは飛べる");
  v.goto(3, 0); assert.equal(v.S.slide, 3);
  // 答えれば進める設定 (quizLock だけ): クイズが出ている間だけ今のスライドまで。ほかは上限なし
  fresh(); v = makeViewer(timeline(), ["quiz"]); await v.start();
  assert.equal(v.ASL.plugins.reach(), null);
  v.next(); v.next(); assert.equal(v.ASL.plugins.reach(), 2);
  v.choose(2); assert.equal(v.ASL.plugins.reach(), null, "答えたら上限なし");
});
