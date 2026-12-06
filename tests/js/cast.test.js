// node --test tests/js : 2 人の舞台 (0.23.0、timeline.config.cast = {main, buddy})。plugins/cast/page.js と web/asl-narr.js
// ナレーションはメインの口で読み (口はいつも動かす)、@say・@char・@expr は相棒。cast が無ければ今までの 1 人
"use strict";
const test = require("node:test");
const assert = require("node:assert");
const path = require("path");
const { install } = require("./fakedom");

// 描き方の代わり: say・表情・表示・置き場所を覚えるだけ
class FakeChar {
  constructor(pkg, base, el) {
    this.pkg = pkg; this.el = el; this.W = 600; this.H = 800; this.feet = [300, 790]; this.pivots = { head: [300, 200] };
    this.says = []; this.expr = "neutral"; this.visible = false; this.plays = [];
  }
  say(o) { this.says.push(o); if (o.onEnd) this.lastEnd = o.onEnd; }
  stopTalk() {} release() {} hideBubble() {} update() {}
  setExpression(e) { this.expr = e; }
  setVisible(v) { this.visible = !!v; }
  play(n) { this.plays.push(n); }
  setFlip(f) { this.flipped = !!f; }
}

async function load(config, chars) {
  const dom = install();
  for (const id of ["chars", "bubbles", "voice"]) { const e = dom.document.createElement("div"); e.id = id; dom.body.appendChild(e); }
  const voice = dom.document.getElementById("voice");
  Object.assign(voice, { pause() {}, play() { return Promise.resolve(); }, currentTime: 0 });
  global.window = global;
  global.Image = class { set src(v) { setTimeout(() => this.onload && this.onload(), 0); } };
  const sent = [], plugins = {};
  const S = { tl: null, slide: 1, step: 0, gen: 0, started: true };
  global.ASL = {
    state: S, t: (k) => k, res: (p) => p, send: (n, d) => sent.push({ n, d }), setSubtitle() {},
    renderers: { layered: FakeChar }, toStage: (x, y) => [x * 1920, y * 1080],
    plugins: { register: (id, f) => { plugins[id] = f(); } }
  };
  const defs = {}, data = {};
  for (const id of chars) { defs[id] = { pkg: "media/characters/" + id + "/character.json", pos: "outright", scale: 0.5 }; data[defs[id].pkg] = { renderer: "layered", parts: {} }; }
  global.ASL_DATA = { characters: data };
  for (const f of [path.join(__dirname, "..", "..", "plugins", "cast", "page.js"), path.join(__dirname, "..", "..", "web", "asl-narr.js")]) {
    delete require.cache[f]; require(f);
  }
  const tl = { size: [1920, 1080], config: config, characters: defs, slides: [] };
  S.tl = tl;
  await plugins.cast.onTimeline(tl);
  await global.ASL.onTimeline(tl);
  return { ASL: global.ASL, S, tl, cast: plugins.cast, C: global.ASL.cast, sent };
}
const slide = (k, enter, nar) => ({ k: k, nSteps: 0, cb: [240, 0, 1440, 1080], enter: enter || [], cues: [], narration: nar });

test("2 人の舞台: メインは左の外・相棒は右の外、ナレーションはメインが口を動かして読む", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const v = await load({ narrator: "character", narrationAuto: false,
    cast: { main: { char: "face", pos: "outleft", scale: 0.5 }, buddy: { char: "msip", pos: "outright", scale: 0.5 } } }, ["face", "msip"]);
  assert.deepEqual(v.cast.probe().main, "main"); assert.deepEqual(v.cast.probe().buddy, "buddy");
  assert.equal(v.C.active, "buddy", "ほかのプラグインの「今のキャラクター」は相棒");
  const sl = slide(1, [], { audio: "n01.wav", dur: 3, marks: [], synth: false, still: true });
  v.tl.slides = [sl];
  v.ASL.onSlideBegin(sl); v.cast.onSlide(sl); v.ASL.onSlide(sl);
  const main = v.C.chars.main, buddy = v.C.chars.buddy;
  assert.ok(main.visible && buddy.visible, "2 人とも見える");
  assert.ok(main.pos.x < 240 && buddy.pos.x > 1680, "メインは左の黒帯、相棒は右の黒帯");
  assert.ok(main.pos.flip && !buddy.pos.flip, "左にいるメインは反転して右を向く");
  assert.match(main.el.style.transform, /scale\(-[0-9.]+,[0-9.]+\)$/);
  assert.ok(main.flipped === true && buddy.flipped === false, "反転を描き方に伝える (目と口など noMirror の層は元の向きに戻す。0.29.0)");
  assert.ok(Math.abs(main.pos.tx - main.feet[0] * main.pos.scale - main.pos.x) < 1e-9, "反転しても足元は同じ所");
  assert.equal(main.says.length, 1, "ナレーションはメインが読む");
  assert.equal(main.says[0].audio, "n01.wav");
  assert.equal(main.says[0].still, false, "吹き込み (synth=false・still=true) でも、メインの口は動かす");
  assert.equal(buddy.says.length, 0, "相棒は読まない");
});

test("2 人の舞台: @say・@expr・@char の位置は相棒。main を名指しすればメイン、@hide は相棒だけ隠す", async () => {
  const v = await load({ cast: { main: { char: "face", pos: "outleft" }, buddy: { char: "msip", pos: "outright" } } }, ["face", "msip"]);
  const sl = slide(1, [
    { kind: "char", pos: ["msip", "left"] }, { kind: "expr", pos: "happy" }, { kind: "expr", pos: ["main", "keen"] },
    { kind: "say", args: { text: "こんにちは" } }]);
  v.tl.slides = [sl];
  v.cast.onSlide(sl);
  const main = v.C.chars.main, buddy = v.C.chars.buddy;
  assert.equal(v.C.charCfg.buddy.pos, "left", "@char msip left は相棒の位置 (名前は役を変えない)");
  assert.equal(v.C.charCfg.main.pos, "outleft");
  assert.equal(buddy.expr, "happy"); assert.equal(main.expr, "keen");
  assert.equal(buddy.says.length, 1); assert.equal(buddy.says[0].text, "こんにちは"); assert.equal(main.says.length, 0);
  // 次のスライドは設定の既定に戻る。@hide は相棒だけ
  const sl2 = slide(2, [{ kind: "hide", pos: [] }]);
  v.tl.slides.push(sl2); v.S.slide = 2;
  v.cast.onSlide(sl2);
  assert.equal(v.C.charCfg.buddy.pos, "outright", "前のスライドの @char を引きずらない");
  assert.ok(main.visible && !buddy.visible);
  // いない役を名指しした @char は何もしない
  const v1 = await load({ cast: { main: [], buddy: { char: "msip", pos: "outright" } } }, ["msip"]);
  const sl3 = slide(1, [{ kind: "char", pos: ["main", "left"] }]); v1.tl.slides = [sl3];
  v1.cast.onSlide(sl3);
  assert.equal(v1.C.charCfg.buddy.pos, "outright");
});

test("2 人の舞台: メインがいなければナレーションは声だけ (相棒は口を動かさない)", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const v = await load({ narrator: "takes", narrationAuto: false, cast: { main: [], buddy: { char: "msip", pos: "outright" } } }, ["msip"]);
  assert.equal(v.cast.probe().main, null); assert.equal(v.C.active, "buddy");
  const sl = slide(1, [], { audio: "n01.wav", dur: 2, marks: [] });
  v.tl.slides = [sl];
  v.ASL.onSlideBegin(sl); v.cast.onSlide(sl); v.ASL.onSlide(sl);
  assert.equal(v.C.chars.buddy.says.length, 0, "相棒はナレーションを読まない");
  assert.ok(v.sent.some((m) => m.n === "sayStart" && m.d.audio === "n01.wav"), "声は #voice で流す");
});

test("2 人の舞台: もう 1 人が声だけでも、左の姿は反転して内側を向く (0.33.0)", async () => {
  const v = await load({ cast: { main: { char: "face", pos: "left" }, buddy: { char: "", voice: true, pos: "outright" } } }, ["face"]);
  const sl = slide(1, []); v.tl.slides = [sl];
  v.cast.onSlide(sl);
  assert.equal(v.C.chars.main.pos.side, "left"); assert.equal(v.C.chars.main.pos.flip, true);
});

test("2 人の舞台: 正面を向いた包み (似顔絵 facing=front) は左でも反転しない。1 人の舞台は左でも反転しない", async () => {
  const v = await load({ cast: { main: { char: "face", pos: "left" }, buddy: { char: "msip", pos: "right" } } }, ["face", "msip"]);
  const sl = slide(1, []); v.tl.slides = [sl];
  v.C.chars.main.pkg.facing = "front"; v.cast.onSlide(sl);
  assert.equal(v.C.chars.main.pos.flip, false);
  delete v.C.chars.main.pkg.facing; v.cast.onSlide(sl);
  assert.equal(v.C.chars.main.pos.flip, true);
  const v1 = await load({ character: "msip" }, ["msip"]);
  const sl1 = slide(1, [{ kind: "char", pos: ["msip", "left"] }]); v1.tl.slides = [sl1];
  v1.cast.onSlide(sl1);
  assert.equal(v1.C.chars.msip.pos.side, "left"); assert.equal(v1.C.chars.msip.pos.flip, false);
});

test("姿の無い役 (声だけ): メインは #voice で読み、サブの @say は声と字幕 (吹き出しの代わり)", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const subs = [];
  const v = await load({ narrator: "character", narrationAuto: false,
    cast: { main: { char: "", voice: true, pos: "outleft", scale: 0.5 }, buddy: { char: "", voice: true, pos: "outright", scale: 0.5 } } }, ["msip"]);
  v.ASL.setSubtitle = (t) => subs.push(t);
  assert.equal(v.cast.probe().mainVoiceOnly, true); assert.equal(v.cast.probe().buddyVoiceOnly, true);
  assert.equal(v.cast.probe().chars, 2, "役は 2 つ、姿は 0");
  const sl = slide(1, [{ kind: "say", args: { text: "こんにちは", mode: "both" }, audio: "s01.wav", dur: 1 }], { audio: "n01.wav", dur: 2, marks: [] });
  v.tl.slides = [sl];
  v.ASL.onSlideBegin(sl); v.cast.onSlide(sl); v.ASL.onSlide(sl);
  assert.ok(v.sent.some((m) => m.n === "sayStart" && m.d.audio === "n01.wav"), "メインの声は #voice で流れ、録画用の sayStart が出る");
  assert.ok(!v.sent.some((m) => m.n === "sayStart" && m.d.audio === "s01.wav"), "@say は読み上げの後に待つ");
  t.mock.timers.tick(2700);                                            // 読み上げの保険 (2 + 0.6 秒) → @say
  assert.ok(v.sent.some((m) => m.n === "sayStart" && m.d.audio === "s01.wav"), "読み終えたら @say の声");
  assert.ok(subs.includes("こんにちは"), "姿が無いので、吹き出しの代わりに字幕");
});

test("メインの姿を @char main のあるスライドだけに出す (shy。mainAppear = char): ほかのスライドでは隠し、声はメインが読む", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const v = await load({ narrator: "character", narrationAuto: false,
    cast: { main: { char: "face", pos: "outleft", scale: 0.5, voice: true, shy: true }, buddy: { char: "msip", pos: "outright", scale: 0.5, voice: true } } }, ["face", "msip"]);
  const s1 = slide(1, [], { audio: "n01.wav", dur: 2, marks: [] });
  const s2 = slide(2, [{ kind: "char", pos: "main" }], { audio: "n02.wav", dur: 2, marks: [] });
  v.tl.slides = [s1, s2];
  v.ASL.onSlideBegin(s1); v.cast.onSlide(s1); v.ASL.onSlide(s1);
  const main = v.C.chars.main, buddy = v.C.chars.buddy;
  assert.ok(!main.visible && buddy.visible, "@char main の無いスライドではメインは隠れる");
  assert.equal(main.says.length, 1, "隠れていても、ナレーションはメインが読む (声)");
  v.S.slide = 2; v.ASL.onSlideBegin(s2); v.cast.onSlide(s2); v.ASL.onSlide(s2);
  assert.ok(main.visible && buddy.visible, "@char main のスライドでは 2 人とも出る");
});

test("cast が無ければ今までの 1 人 (吹き込みなら口を止める)", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const v = await load({ narrator: "character", narrationAuto: false, character: "msip" }, ["msip"]);
  assert.equal(v.C.active, "msip"); assert.equal(v.cast.probe().main, null);
  const sl = slide(1, [], { audio: "n01.wav", dur: 2, marks: [], synth: false });
  v.tl.slides = [sl];
  v.ASL.onSlideBegin(sl); v.cast.onSlide(sl); v.ASL.onSlide(sl);
  const ch = v.C.chars.msip;
  assert.equal(ch.says.length, 1); assert.equal(ch.says[0].still, true);
});
