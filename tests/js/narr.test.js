// node --test tests/js : 長い字幕を分けて順に出す (web/asl-narr.js の splitSub・読み上げの字幕・台本の字幕)
"use strict";
const test = require("node:test");
const assert = require("node:assert");
const path = require("path");

// asl-narr.js が使う分だけの ASL と document (声の <audio> は鳴らさない)
function load(config) {
  const subs = [];
  const voice = { pause() {}, play() { return Promise.resolve(); }, set src(v) {}, currentTime: 0 };
  global.document = { getElementById: (id) => (id === "voice" ? voice : null) };
  global.window = global;
  const S = { tl: null, slide: 1, step: 0, gen: 0, started: true };
  global.ASL = { state: S, t: (k) => k, send() {}, res: (p) => p, setSubtitle: (t) => subs.push(t) };
  const f = path.join(__dirname, "..", "..", "web", "asl-narr.js");
  delete require.cache[f]; require(f);
  const tl = { config: config, slides: [] };
  S.tl = tl;
  return { ASL: global.ASL, S, tl, subs, last: () => subs[subs.length - 1] };
}

test("分け方は slc.splitSubtitle と同じ (tests/tSlc.m の subtitleSplit と同じ例)", () => {
  const { ASL } = load({});
  assert.deepEqual(ASL.splitSub("本日は概要です。まず市場！次に、競合、そして価格です", 8, "ja"), ["本日は概要です", "まず市場！", "次に、競合、", "そして価格です"]);
  assert.deepEqual(ASL.splitSub("あいうえおかきくけこさしす", 5, "ja"), ["あいうえお", "かきくけこ", "さしす"]);
  assert.deepEqual(ASL.splitSub("", 10, "ja"), []);
  assert.deepEqual(ASL.splitSub("これは AnimatedSlide のデモです", 20, "ja"), ["これは AnimatedSlide", "のデモです"], "文の中の英単語は切らない");
  assert.deepEqual(ASL.splitSub("あいうえおABCDEFGHかきく", 8, "ja"), ["あいうえお", "ABCDEFGH", "かきく"]);
  assert.deepEqual(ASL.splitSub("これは AnimatedSlide のデモです", 12, "ja"), ["これは", "AnimatedSlide", "のデモです"], "上限より長い英単語も切らない");
  assert.deepEqual(ASL.splitSub("First sentence here. Second one, which is rather long and keeps going on.", 30, "en"),
    ["First sentence here.", "Second one,", "which is rather long and keeps", "going on."]);
  assert.deepEqual(ASL.splitSub("長い。文です。", 0, "ja"), ["長い。文です。"], "上限が 0 (古い資料) なら分けない");
});

test("代理モード: 読み上げの時刻 (subs の t) で字幕を替える", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const v = load({ narrator: "character", subLangs: "ja", narrationAuto: false });
  const sl = { k: 1, nSteps: 0, narration: { audio: "a.wav", dur: 4, marks: [], sub: { ja: "一。二。" },
    subs: { ja: [{ s: "一", t: 0 }, { s: "二", t: 1.5 }] } } };
  v.tl.slides = [sl];
  await v.ASL.onTimeline(v.tl);
  v.ASL.onSlide(sl);
  assert.equal(v.last(), "一");
  t.mock.timers.tick(1400); assert.equal(v.last(), "一");
  t.mock.timers.tick(200); assert.equal(v.last(), "二");
  // 字幕が 1 つ (jsonencode が配列にしない) でも、subs の無い古い資料でも出る
  sl.narration.subs = { ja: { s: "全部", t: 0 } }; v.ASL.onSlide(sl); assert.equal(v.last(), "全部");
  delete sl.narration.subs; v.ASL.onSlide(sl); assert.equal(v.last(), "一。二。");
});

test("台本の字幕: 段階の文を上限で分け、文字数 ÷ 読む速さの秒で次へ。段階が変わったらそこから", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const v = load({ subtitle: "script", subLangs: "ja", subMaxChars: 10, subRate: 5 });
  const sl = { k: 1, nSteps: 1, text: { ja: "はじめの文はここまでです。つぎの文、ここまで。最後の段階の文です。" }, textMarks: { ja: [24] } };
  v.tl.slides = [sl];
  await v.ASL.onTimeline(v.tl);
  v.ASL.onStep(sl, 0);
  assert.equal(v.last(), "はじめの文はここまで");                  // 10 字で切る (「、」が無い)
  t.mock.timers.tick(1900); assert.equal(v.last(), "はじめの文はここまで");
  t.mock.timers.tick(200); assert.equal(v.last(), "です");          // 10 字 ÷ 5 字/秒 = 2 秒
  t.mock.timers.tick(400); assert.equal(v.last(), "つぎの文、ここまで");   // 「です」2 字 = 0.4 秒
  v.ASL.onStep(sl, 1);
  assert.equal(v.last(), "最後の段階の文です");
  t.mock.timers.tick(10000); assert.equal(v.last(), "最後の段階の文です", "前の段階の timer は効かない");
});

test("台本の字幕: 2 つの言語は遅い方の長さに合わせて、それぞれ文字数の比で替える", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const v = load({ subtitle: "script", subLangs: "ja,en", subMaxChars: 4, subMaxCharsEn: 12, subRate: 2, subRateEn: 100 });
  const sl = { k: 1, nSteps: 0, text: { ja: "あいうえ。かきくけ。", en: "One two. Three four." } };
  v.tl.slides = [sl];
  await v.ASL.onTimeline(v.tl);
  v.ASL.onStep(sl, 0);
  assert.equal(v.last(), "あいうえ\nOne two.");
  t.mock.timers.tick(2000); assert.equal(v.last(), "かきくけ\nThree four.");   // 日本語 8 字 ÷ 2 = 4 秒。英語は 8 / 19 × 4 秒で替わる
});

test("台本の字幕: 始めたとき (onStarted) も段階 0 の字幕を出す", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const v = load({ subtitle: "script", subLangs: "ja", subMaxChars: 40, subRate: 8 });
  const sl = { k: 1, nSteps: 0, text: { ja: "最初の文です。" } };
  v.tl.slides = [sl];
  await v.ASL.onTimeline(v.tl);
  v.ASL.onStep(sl, 0);
  v.ASL.onStarted();
  assert.equal(v.last(), "最初の文です");
});

test("段階を手で動かすと、その段階の印の時刻から読み直す (声・字幕・後の段階)。印より後の段階では読み上げをやめる (0.36.0)", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const v = load({ narrator: "character", subLangs: "ja", narrationAuto: false });
  const gotos = [];
  v.ASL.goto = (k, step) => { gotos.push(step); v.S.step = step; };
  const voice = document.getElementById("voice");
  const sl = { k: 1, nSteps: 4, narration: { audio: "a.wav", dur: 6, marks: [1, 2, 3], sub: { ja: "零一二三" },
    subs: { ja: [{ s: "零", t: 0 }, { s: "一", t: 1 }, { s: "二", t: 2 }, { s: "三", t: 3 }] } } };
  v.tl.slides = [sl];
  await v.ASL.onTimeline(v.tl);
  v.ASL.onSlide(sl);
  assert.equal(voice.currentTime, 0, "スライドに入ったら始めから");
  t.mock.timers.tick(1100); assert.deepEqual(gotos, [1]);
  gotos.length = 0;
  v.S.step = 2; v.ASL.onUserNav(1, 2, false);                       // → で段階 2 へ
  assert.equal(voice.currentTime, 2, "段階 2 の印 (2 秒) から読む");
  assert.equal(v.last(), "二", "字幕もその時刻の文");
  assert.ok(v.ASL.narr.running, "読み上げは続く");
  t.mock.timers.tick(900); assert.deepEqual(gotos, [], "前の読み上げの段階の予定は捨てる");
  t.mock.timers.tick(200); assert.deepEqual(gotos, [3], "段階 3 は 1 秒後 (3 − 2 秒)");
  assert.equal(v.last(), "三");
  v.S.step = 0; v.ASL.onUserNav(1, 0, false);                       // ← で段階 0 (始め) へ
  assert.equal(voice.currentTime, 0, "段階 0 なら始めから");
  assert.equal(v.last(), "零");
  v.S.step = 4; v.ASL.onUserNav(1, 4, false);                       // 印より後の段階 (クイズ・まとめ)
  assert.ok(!v.ASL.narr.running, "印より後の段階では読み上げをやめる");
  assert.equal(v.last(), "", "字幕も消す");
});

test("声の無いスライドでは止まる (narrationHoldSilent、0.41.0): 間を置いて次へ進まない。オフなら今までどおり進む", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  for (const hold of [true, false]) {
    const v = load({ narrator: "character", subLangs: "none", narrationAuto: true, narrationGap: 1, narrationHoldSilent: hold });
    const gone = []; v.ASL.goto = (k) => gone.push(k); v.ASL.nextSlide = () => gone.push("next");
    const s1 = { k: 1, nSteps: 0 }, s2 = { k: 2, nSteps: 0, narration: { audio: "a.wav", dur: 2, marks: [] } };
    v.tl.slides = [s1, s2];
    await v.ASL.onTimeline(v.tl);
    v.ASL.onSlide(s1);
    t.mock.timers.tick(5000); await Promise.resolve(); t.mock.timers.tick(5000);
    if (hold) assert.equal(gone.length, 0, "止まったまま"); else assert.ok(gone.length > 0, "オフなら次へ進む");
    assert.equal(typeof v.ASL.narr.hold, "function", "始める前のセリフを預かる N.hold を上書きしない");
  }
});

test("一時停止 (K): 段階の時計と字幕を止め、続けると止めた秒から読む。手で動かしたら一時停止はやめる (0.42.0)", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const v = load({ narrator: "character", subLangs: "ja", narrationAuto: false });
  const steps = [];
  v.ASL.goto = (k, step) => { steps.push(step); v.S.step = step; };
  const sl = { k: 1, nSteps: 2, narration: { audio: "a.wav", dur: 6, marks: [1, 4], sub: { ja: "一。二。三。" },
    subs: { ja: [{ s: "一", t: 0 }, { s: "二", t: 2 }, { s: "三", t: 5 }] } } };
  v.tl.slides = [sl];
  await v.ASL.onTimeline(v.tl);
  v.ASL.onSlide(sl);
  t.mock.timers.tick(1500); assert.deepEqual(steps, [1]);
  document.getElementById("voice").currentTime = 1.5;           // 声の位置 (一時停止で覚える)
  v.ASL.togglePause();
  assert.ok(v.ASL.narr.isPaused());
  t.mock.timers.tick(5000); assert.deepEqual(steps, [1], "止めている間は段階が進まない");
  v.ASL.togglePause();                                          // 続ける: 1.5 秒から
  assert.ok(!v.ASL.narr.isPaused());
  assert.equal(v.last(), "一", "1.5 秒の字幕から");
  t.mock.timers.tick(600); assert.equal(v.last(), "二");         // 2 秒 − 1.5 秒
  t.mock.timers.tick(2000); assert.deepEqual(steps, [1, 2]);     // 段階 2 は 4 秒 − 1.5 秒 = 2.5 秒後
  // 止めてから手で段階を動かしたら、一時停止はやめる
  v.ASL.togglePause(); assert.ok(v.ASL.narr.isPaused());
  v.ASL.onUserNav(1, 1, false);
  assert.ok(!v.ASL.narr.isPaused());
});

test("再生の速度 (< >・×1。0.44.0): 声は playbackRate、段階の印と字幕は声の秒 ÷ 速度。途中で替えたら今の声の位置から", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const v = load({ narrator: "character", subLangs: "ja", narrationAuto: false });
  const steps = [];
  v.ASL.goto = (k, step) => { steps.push(step); v.S.step = step; };
  const sl = { k: 1, nSteps: 2, narration: { audio: "a.wav", dur: 8, marks: [2, 6], sub: { ja: "一。二。三。" },
    subs: { ja: [{ s: "一", t: 0 }, { s: "二", t: 3 }, { s: "三", t: 7 }] } } };
  v.tl.slides = [sl];
  await v.ASL.onTimeline(v.tl);
  const voice = document.getElementById("voice");
  v.ASL.setRate(2);                                             // 読む前に ×2
  v.ASL.onSlide(sl);
  assert.equal(voice.playbackRate, 2, "声の速度");
  t.mock.timers.tick(900); assert.deepEqual(steps, []);
  t.mock.timers.tick(200); assert.deepEqual(steps, [1], "段階 1 は 2 秒 ÷ 2 = 1 秒後");
  t.mock.timers.tick(400); assert.equal(v.last(), "二", "字幕は 3 秒 ÷ 2 = 1.5 秒後");
  // 読んでいる途中で ×1 に戻す: 声の 3 秒の位置から、残りは実時間で読む
  voice.currentTime = 3;
  v.ASL.setRate(1);
  assert.equal(voice.playbackRate, 1);
  assert.equal(v.last(), "二", "今の位置の字幕のまま");
  t.mock.timers.tick(2900); assert.deepEqual(steps, [1]);
  t.mock.timers.tick(200); assert.deepEqual(steps, [1, 2], "段階 2 は 6 秒 − 3 秒 = 3 秒後");
  // 一段ずつ (端で止まる) と、順に回す (右上のボタン)
  v.ASL.setRate(1); v.ASL.stepRate(+1); assert.equal(v.ASL.narr.rate, 1.25);
  v.ASL.setRate(2); v.ASL.stepRate(+1); assert.equal(v.ASL.narr.rate, 2, "×2 で止まる");
  v.ASL.stepRate(0); assert.equal(v.ASL.narr.rate, 0.75, "回すと ×2 の次は ×0.75");
  v.ASL.stepRate(-1); assert.equal(v.ASL.narr.rate, 0.75, "×0.75 で止まる");
});

test("リピート再生 (R・🔁。0.45.0): オンなら最後のスライドを読み終えた後に最初のスライドへ。オフなら止まる", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  for (const loop of [false, true]) {
    const v = load({ narrator: "character", subLangs: "none", narrationAuto: true, narrationGap: 1 });
    const gone = []; v.ASL.goto = (k) => gone.push(k);
    const nar = { audio: "a.wav", dur: 2, marks: [] };
    const s1 = { k: 1, nSteps: 0, narration: nar }, s2 = { k: 2, nSteps: 0, narration: nar };
    v.tl.slides = [s1, s2];
    await v.ASL.onTimeline(v.tl);
    if (loop) v.ASL.toggleLoop();
    assert.equal(v.ASL.isLoop(), loop);
    v.S.slide = 2; v.ASL.onSlide(s2);
    for (let i = 0; i < 4; i++) { t.mock.timers.tick(3000); await new Promise((r) => setImmediate(r)); }
    assert.deepEqual(gone, loop ? [1] : [], loop ? "最初のスライドへ" : "最後で止まる");
  }
});

test("字幕の言語を読んでいる途中で替える (ASL.subLangs。A キー): いまの字幕をその言語で出し直す", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const v = load({ narrator: "character", subLangs: "ja", narrationAuto: false });
  let langs = null;
  v.ASL.subLangs = () => langs || "ja";
  const sl = { k: 1, nSteps: 0, narration: { audio: "a.wav", dur: 4, marks: [], sub: { ja: "一。二。", en: "One. Two." },
    subs: { ja: [{ s: "一", t: 0 }, { s: "二", t: 1.5 }], en: [{ s: "One.", t: 0 }, { s: "Two.", t: 1.0 }] } } };
  v.tl.slides = [sl];
  await v.ASL.onTimeline(v.tl);
  v.ASL.onSlide(sl);
  assert.equal(v.last(), "一", "始めは設定の言語だけ (英語の字幕があっても出さない)");
  t.mock.timers.tick(1200); assert.equal(v.last(), "一");
  langs = "en"; v.ASL.onSubLang(); assert.equal(v.last(), "Two.", "1.2 秒の英語の字幕");
  langs = "ja,en"; v.ASL.onSubLang(); assert.equal(v.last(), "一\nTwo.");
  t.mock.timers.tick(400); assert.equal(v.last(), "二\nTwo.");
  langs = "ja"; v.ASL.onSubLang(); assert.equal(v.last(), "二");
});

test("字幕の言語を替える: 台本の字幕 (読み上げの無いとき) も出し直す", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const v = load({ subtitle: "script", subLangs: "ja", subMaxChars: 40, subMaxCharsEn: 80, subRate: 8 });
  let langs = "ja";
  v.ASL.subLangs = () => langs;
  const sl = { k: 1, nSteps: 0, text: { ja: "あいうえ。", en: "One two." } };
  v.tl.slides = [sl];
  await v.ASL.onTimeline(v.tl);
  v.ASL.onStep(sl, 0);
  assert.equal(v.last(), "あいうえ");
  langs = "en"; v.ASL.onSubLang(); assert.equal(v.last(), "One two.");
});
