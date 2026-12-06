/* Cast plugin (plugins/cast): puts characters on the stage and drives them from the timeline
   (@char / @expr / @say on slide enter = slides[k].enter, @cue at steps = slides[k].cues) and from MATLAB ("act" / "say" events).
   The renderer is chosen by character.json "renderer" from ASL.renderers (default "layered" = ASL.Character in asl-char.js).
   viewer.js calls onSlide / onStep before the narration (asl-narr.js), as before 0.10.0.
   0.23.0: timeline.config.cast = {main: {char, pos, scale} | null, buddy: {...} | null} puts two people on the stage.
   main = the person who reads the narration (portrait or character; asl-narr.js speaks through ASL.cast.narrator()),
   buddy = the companion (@char / @expr / @cue / @say / replies). The instances are keyed by role ("main" / "buddy"),
   so C.active (= buddy, or main when there is no buddy) keeps working for the other plugins. No cast = one character as before.
   0.24.0: a role may have a voice but no figure ({char: "", voice: true}): it is a VoiceOnly "character" that plays the audio
   through #voice, shows the text as a subtitle instead of a bubble, and does nothing on the stage. */
(function () {
  "use strict";
  const ASL = window.ASL;
  const $ = (id) => document.getElementById(id);
  const C = { chars: {}, pkgs: {}, active: null, visible: true, W: 1920, H: 1080, charCfg: {}, defCfg: {}, cast: null, hidden: {}, buddyMute: false };
  ASL.cast = C;

  // 姿の無い役 (声だけ): ASL.Character と同じ口 (say / stopTalk / …) を持ち、音は #voice で流し、文は字幕に出す
  class VoiceOnly {
    constructor(role) { this.role = role; this.voiceOnly = true; this.pkg = {}; this.visible = false; this.expr = "neutral"; this.talk = null; this.pos = { x: 0, y: 0, scale: 1, flip: false, side: "right" }; }
    say(o) {
      o = o || {};
      if (!o.fromNarration && ASL.state && ASL.state.tl && !ASL.state.started && ASL.narr && ASL.narr.hold) { ASL.narr.hold(this, o); return; }
      if (!o.fromNarration && ASL.narr && ASL.narr.running && ASL.narr.enqueue) { ASL.narr.enqueue(this, o); return; }
      const mode = o.mode || "both";
      const sec = o.dur || Math.max(1.5, 0.11 * (o.text || "").length);
      const talk = { onEnd: o.onEnd || null, guard: 0, audio: null, sub: false };
      this.talk = talk;
      if (o.text && mode !== "tts" && ASL.setSubtitle) { ASL.setSubtitle(o.text); talk.sub = true; }   // 吹き出しの代わり (読み上げ自体は text が空)
      const a = $("voice");
      if (o.audio && mode !== "bubble" && a) {
        try {
          a.pause(); a.src = ASL.res(o.audio); a.currentTime = 0;
          const p = a.play(); if (p && p.catch) p.catch(() => {});
          talk.audio = a;
          a.onended = () => { if (this.talk === talk) this.endTalk(); };
          if (ASL.send) ASL.send("sayStart", { audio: o.audio, dur: o.dur || 0 });   // 録画の音声トラック用
        } catch (e) { /* ignore */ }
      }
      talk.guard = setTimeout(() => { if (this.talk === talk) this.endTalk(); }, (sec + 0.6) * 1000);   // 音が出ない PC でも終える
    }
    endTalk() {
      const t = this.talk; if (!t) return;
      clearTimeout(t.guard); this.talk = null;
      if (t.sub && ASL.setSubtitle && !(ASL.narr && ASL.narr.running)) ASL.setSubtitle("");
      if (t.onEnd) t.onEnd();
      if (this.onSayEnd) this.onSayEnd();
    }
    stopTalk() { if (this.talk && this.talk.audio) { try { this.talk.audio.pause(); } catch (e) { /* ignore */ } } if (this.talk) { this.talk.onEnd = null; this.endTalk(); } }
    setExpression(e) { this.expr = e; }
    setVisible() {} play() {} release() {} hideBubble() {} showBubble() {} lookAt() {} update() {}
  }

  // ---------- load packages from timeline ----------
  async function onTimeline(tl) {
    C.W = (tl.size && tl.size[0]) || 1920; C.H = (tl.size && tl.size[1]) || 1080;
    for (const id of Object.keys(C.chars)) { try { C.chars[id].stopTalk(); } catch (e) { /* ignore */ } }   // 前の資料のキャラクターを止める
    const host = $("chars"); host.innerHTML = ""; $("bubbles").innerHTML = "";
    C.chars = {}; C.pkgs = {}; C.visible = true;
    const defs = tl.characters || {};
    const cast = tl.config && tl.config.cast;
    C.cast = null; C.hidden = {};
    if (cast && typeof cast === "object" && !Array.isArray(cast)) {
      // 2 人の舞台: 役ごとに 1 人 (同じキャラクターの包みでも別の人として置ける)。MATLAB の空 (null) は [] で来る
      C.cast = { main: null, buddy: null };
      for (const role of ["main", "buddy"]) {
        const r = cast[role];
        if (!r || Array.isArray(r)) continue;                       // 役なし (MATLAB の [] は [] で来る)
        if (r.char && defs[r.char]) { if (await addChar(role, defs[r.char], r)) C.cast[role] = role; }
        else if (r.voice) { C.chars[role] = new VoiceOnly(role); C.cast[role] = role; }   // 姿なし・声だけ
      }
      C.active = C.cast.buddy || C.cast.main;
      return;
    }
    for (const id of Object.keys(defs)) await addChar(id, defs[id], null);
    if (tl.config && tl.config.character && C.chars[tl.config.character]) C.active = tl.config.character;
    else C.active = Object.keys(C.chars)[0] || null;
  }
  async function addChar(key, d, role) {
    try {
      let pkg = window.ASL_DATA && window.ASL_DATA.characters ? window.ASL_DATA.characters[d.pkg] : null;   // 埋め込み (standalone / PWA)
      if (!pkg) { const r = await fetch(d.pkg + "?v=" + Date.now(), { cache: "no-store" }); pkg = await r.json(); }
      const base = d.pkg.replace(/character\.json.*$/, "");
      const el = document.createElement("div"); el.id = "char-" + key; $("chars").appendChild(el);
      const R = (ASL.renderers || {})[pkg.renderer || "layered"];   // 描き方 (factory)。知らないものはエラーにして飛ばす
      if (!R) throw new Error("unknown renderer: " + pkg.renderer);
      const ch = new R(pkg, base, el);
      ch.audioEl = $("voice"); ch.bubbleHost = $("bubbles");
      ch.placeBubbleFn = (b) => placeBubble(ch, b);
      ch.onSayEnd = () => ASL.send("sayEnd", { char: key });
      C.chars[key] = ch; C.pkgs[key] = pkg;
      const pos = (role && role.pos) || d.pos || (key === "main" ? "outleft" : "right");
      C.defCfg[key] = { pos: pos, scale: (role && +role.scale) || d.scale || 0.5 };   // 設定の既定 (スライドごとに戻す)
      C.charCfg[key] = Object.assign({}, C.defCfg[key]);
      place(ch, C.charCfg[key].pos, C.charCfg[key].scale);
      ch.setVisible(false);
      await preload(pkg, base);     // 部品の画像を先に読む (1 枚目でキャラクターが出ないのを防ぐ)
      return true;
    } catch (e) { ASL.send("error", { where: "character", id: key, message: String(e) }); return false; }
  }

  function preload(pkg, base) {
    const urls = [];
    for (const layer of Object.keys(pkg.parts || {})) {
      const p = pkg.parts[layer];
      const list = (typeof p === "string") ? [p] : Object.values(p || {});
      for (const v of list) if (v) urls.push(ASL.res(/^(data:|blob:|https?:)/.test(v) ? v : base + v));
    }
    return Promise.all(urls.map((u) => new Promise((res) => {
      const im = new Image(); im.onload = res; im.onerror = res; im.src = u;
    })));
  }

  function slideBox() {
    // キャラクターはスライドの領域 (contentBox) を基準に置く (レターボックスの黒帯に出ないように)
    const sl = ASL.state.tl ? ASL.state.tl.slides[ASL.state.slide - 1] : null;
    const cb = (sl && sl.cb) || [0, 0, C.W, C.H];
    return { x: cb[0], y: cb[1], w: cb[2], h: cb[3] };
  }
  function place(ch, pos, scale) {
    const B = slideBox();
    let s = (scale || 0.5) * B.h / ch.H;          // character canvas height -> fraction of the slide height
    let fx, fy = B.y + B.h * 0.995;
    // 右の外・左の外 (outright / outleft): スライドの外の余白 (4:3 を 16:9 で映したときの黒帯) の中央に、
    // 余白の幅に収まる大きさで置く (本文に重ならない)。余白が狭いとき (16:9 のスライドなど) は right / left に戻す
    if (pos === "outright" || pos === "outleft") {
      const room = pos === "outright" ? C.W - (B.x + B.w) : B.x;
      if (room >= 120) {
        s = Math.min(s, room / (ch.W * 0.85));
        fx = pos === "outright" ? B.x + B.w + room / 2 : room / 2;
        fy = B.y + B.h * 0.97;
      } else pos = pos === "outright" ? "right" : "left";
    }
    if (fx !== undefined) { /* 決まった */ }
    else if (typeof pos === "string" && /^[0-9.]+\s*,\s*[0-9.]+$/.test(pos)) { const p = pos.split(","); fx = B.x + (+p[0]) * B.w; fy = B.y + (+p[1]) * B.h; }
    else if (pos === "left") fx = B.x + B.w * 0.12; else if (pos === "center") fx = B.x + B.w * 0.5; else fx = B.x + B.w * 0.88;
    const side = fx > B.x + B.w / 2 ? "right" : "left";
    // 2 人の舞台で左にいる人は左右を反転して、右 (相棒・スライドの方) を向く。
    // 相棒が声だけでも同じ (腕を内側、しっぽを外側に)。
    // 正面を向いた包み (似顔絵。character.json の "facing": "front") は反転しない
    const flip = !!(C.cast && side === "left" && (ch.pkg || {}).facing !== "front");
    const tx = flip ? fx + ch.feet[0] * s : fx - ch.feet[0] * s, ty = fy - ch.feet[1] * s;
    ch.pos = { x: fx, y: fy, scale: s, tx: tx, ty: ty, side: side, mirror: false, flip: flip };
    ch.el.style.transformOrigin = "0 0";
    ch.el.style.transform = "translate(" + tx + "px," + ty + "px) scale(" + (flip ? -s : s) + "," + s + ")";
    if (ch.setFlip) ch.setFlip(flip);               // 目と口など (包みの noMirror) は反転しない
    ch.bubbleLeft = ch.pos.side === "right";
  }
  function placeBubble(ch, b) {
    // 吹き出しは頭の上に置き、三角 (しっぽ) が頭に向かって下を向くようにする
    // (以前は頭の横に置いて三角を横に向けていたが、頭の上に外れて「キャラクターから出ていない」ように見えた)
    const s = ch.pos.scale;
    const headX = ch.pos.tx + (ch.pos.flip ? -1 : 1) * ch.pivots.head[0] * s;
    const headTop = ch.pos.ty + (ch.pivots.head[1] - ch.H * 0.31) * s;      // 頭のてっぺん (角の付け根) のあたり
    b.style.maxWidth = Math.min(620, C.W * 0.34) + "px";
    b.style.top = "auto";
    b.style.bottom = Math.max(20, C.H - headTop + 30) + "px";                 // 三角 (34px) の先が頭に触れる高さ
    b.classList.remove("tail-left", "tail-right");
    if (ch.pos.side === "right") {
      b.style.right = Math.max(10, C.W - (headX + 70 * s)) + "px"; b.style.left = "auto";   // 右端が頭の少し右 → 三角 (右から 44px) が頭の上に来る
      b.classList.add("tail-br"); b.classList.remove("tail-bl");
    } else {
      b.style.left = Math.max(10, headX - 70 * s) + "px"; b.style.right = "auto";
      b.classList.add("tail-bl"); b.classList.remove("tail-br");
    }
    avoidQuiz(ch, b);
  }
  // クイズのパネル (#quiz は吹き出しより上の層) に吹き出しが重なると、答えのセリフ (right= / wrong=) が隠れる。
  // 重なるときは、頭の側の端 (三角の位置) はそのままに、パネルの外側に収まるよう幅を狭める。
  // 狭めても 300px に満たないときは、吹き出しの層をパネルより上に出す (パネルの文字に重なっても、セリフは読める)
  function avoidQuiz(ch, b) {
    const layer = b.parentNode; if (layer && layer.style) layer.style.zIndex = "";
    const p = typeof document !== "undefined" && document.querySelector("#quiz .quiz-panel");
    if (!p || !b.offsetWidth) return;
    const pl = parseFloat(p.style.left) || 0, pt = parseFloat(p.style.top) || 0, pw = p.offsetWidth, ph = p.offsetHeight;
    if (!pw || !ph) return;
    const over = () => { const bl = b.offsetLeft, bt = b.offsetTop;
      return bl < pl + pw && bl + b.offsetWidth > pl && bt < pt + ph && bt + b.offsetHeight > pt; };
    if (!over()) return;
    const gap = 24, right = ch.pos.side === "right";
    const cs = getComputedStyle(b), pad = ["paddingLeft", "paddingRight", "borderLeftWidth", "borderRightWidth"]
      .reduce((a, k) => a + (parseFloat(cs[k]) || 0), 0);                     // max-width は中身の幅 (余白と枠を含まない)
    const room = (right ? (C.W - (parseFloat(b.style.right) || 0)) - (pl + pw + gap)
                        : pl - gap - (parseFloat(b.style.left) || 0)) - pad;
    if (room >= 300) { b.style.maxWidth = room + "px"; if (!over()) return; }
    if (layer && layer.style) layer.style.zIndex = "1";
  }
  // 舞台の位置 → キャラクターの中の位置 (反転していれば x を戻す。腕の向きはこの中の座標で決まるので、反転してもそのまま合う)
  function stageToChar(ch, sx, sy) { return [(ch.pos.flip ? ch.pos.tx - sx : sx - ch.pos.tx) / ch.pos.scale, (sy - ch.pos.ty) / ch.pos.scale]; }

  // ---------- timeline hooks ----------
  function cur() { return C.active ? C.chars[C.active] : null; }
  // サブのセリフ (@say・@cue say・相棒の返事・質問)。M で声を止めているときは吹き出し (姿が無ければ字幕) だけ
  function buddySay(ch, o) { if (C.buddyMute) o = Object.assign({}, o, { mode: "bubble", audio: null }); ch.say(o); }
  ASL.toggleBuddyVoice = function () {
    C.buddyMute = !C.buddyMute;
    if (ASL.hudNote) ASL.hudNote(C.buddyMute ? ASL.t("buddyOff") : "");
    if (C.buddyMute) { const ch = cur(); if (ch && ch.talk && ch.talk.audio) { try { ch.talk.audio.pause(); } catch (e) { /* ignore */ } } }
  };
  // ナレーションを読む人 (asl-narr.js): 2 人の舞台ならメイン (いなければ null = 声だけ)、1 人なら今のキャラクター
  C.narrator = () => (C.cast ? (C.cast.main ? C.chars[C.cast.main] : null) : cur());
  C.main = () => (C.cast ? (C.cast.main ? C.chars[C.cast.main] : null) : cur());
  C.buddy = () => cur();
  function shown(key) { return C.visible && !C.hidden[key]; }
  function onSlideCast(sl) {
    // 2 人の舞台: 位置と大きさは役ごとに設定の既定へ戻し、このスライドの @char を当てる。
    // @char / @expr / @hide / @say は相棒 (いなければメイン)。最初の引数が main / buddy なら、その役を名指し
    C.hidden = {};
    const roleOf = (P) => {
      if (P[0] !== "main" && P[0] !== "buddy") return C.active;
      const key = P.shift();
      return C.chars[key] ? key : null;                // いない役を名指ししたら何もしない
    };
    const set = {}, says = [], named = {};
    for (const e of (sl.enter || [])) {
      const P = Array.isArray(e.pos) ? e.pos.slice() : (e.pos != null && e.pos !== "" ? [String(e.pos)] : []);
      if (e.kind === "char") {
        const key = roleOf(P); if (!key) continue;
        named[key] = true;
        if (P[0] && defsHas(P[0])) P.shift();          // キャラクターの名前は役の姿を変えない (読み飛ばす)
        const pos = P[0] || null;
        set[key] = Object.assign(set[key] || {}, pos ? { pos: pos } : {}, e.args && e.args.scale ? { scale: +e.args.scale } : {});
      }
      if (e.kind === "expr") { const key = roleOf(P); if (key && P[0]) (set[key] = set[key] || {}).expr = P[0]; }
      if (e.kind === "hide") { const key = roleOf(P); if (key) C.hidden[key] = true; }
      if (e.kind === "say" && e.args && e.args.text) says.push(e);
    }
    // 姿を出すのが @char main のあるスライドだけの役 (config.cast.<役>.shy。mainAppear = "char"): ほかのスライドでは隠す (声は出る)
    const cast = (ASL.state.tl && ASL.state.tl.config && ASL.state.tl.config.cast) || {};
    for (const key of Object.keys(C.chars)) { const r = cast[key]; if (r && !Array.isArray(r) && r.shy && !named[key]) C.hidden[key] = true; }
    for (const key of Object.keys(C.chars)) {
      const ch = C.chars[key], o = set[key] || {};
      if (ch.voiceOnly) { ch.setExpression(o.expr || "neutral"); continue; }
      const cc = C.charCfg[key] = Object.assign({}, C.defCfg[key] || { pos: "right", scale: 0.5 });
      if (o.pos) cc.pos = o.pos;
      if (o.scale) cc.scale = o.scale;
      place(ch, cc.pos, cc.scale);
      ch.setVisible(shown(key));
      ch.release(); ch.hideBubble();
      ch.setExpression(o.expr || "neutral");
      if (o.expr && o.expr !== "neutral" && !["thinking"].includes(o.expr)) ch.play("nod");
    }
    const ch = cur(); if (!ch) return;
    for (const e of says) buddySay(ch, { text: e.args.text, mode: e.args.mode || (ASL.state.tl.config || {}).sayMode || "both", audio: e.audio ? e.audio : null, env: e.env || null, dur: e.dur ? +e.dur : undefined });
  }
  // @char の位置引数が「位置」か「キャラクターの名前」か (2 人の舞台では名前は役を変えない)
  function defsHas(name) { const t = ASL.state.tl; return !!(t && t.characters && t.characters[name]); }
  function onSlide(sl) {
    if (C.cast) { onSlideCast(sl); return; }
    // which character, where
    let id = C.active, pos = null, scale = null, expr = null, says = [];
    for (const e of (sl.enter || [])) {
      // 位置引数が 1 つだと jsonencode が配列にせず文字列になる ("@char msip" → pos: "msip")。必ず配列として読む
      // (以前は "msip"[0] = "m" を名前と見てキャラクターを隠し、"@expr happy" も "h" になっていた)
      const P = Array.isArray(e.pos) ? e.pos : (e.pos != null && e.pos !== "" ? [String(e.pos)] : []);
      if (e.kind === "char") { if (P[0]) id = P[0]; if (P[1]) pos = P[1]; if (e.args && e.args.scale) scale = +e.args.scale; }
      if (e.kind === "expr" && P[0]) expr = P[0];
      if (e.kind === "hide") id = null;
      if (e.kind === "say" && e.args && e.args.text) says.push(e);
    }
    for (const k of Object.keys(C.chars)) C.chars[k].setVisible(C.visible && k === id);
    C.active = id && C.chars[id] ? id : (C.chars[id] ? id : C.active);
    const ch = cur(); if (!ch) return;
    // 位置と大きさは設定の既定に戻してから、このスライドの @char の指定を当てる
    // (前のスライドの指定を引きずらない。どのキャラクターを出すかだけは引き継ぐ)
    const cc = C.charCfg[C.active] = Object.assign({}, C.defCfg[C.active] || { pos: "right", scale: 0.5 });
    if (pos) cc.pos = pos;
    if (scale) cc.scale = scale;
    place(ch, cc.pos, cc.scale);              // スライドごとに置き直す (ページの大きさが変わっても合う)
    ch.release(); ch.hideBubble();
    ch.setExpression(expr || "neutral");
    if (expr && expr !== "neutral" && !["thinking"].includes(expr)) ch.play("nod");
    for (const e of says) buddySay(ch, { text: e.args.text, mode: e.args.mode || (ASL.state.tl.config || {}).sayMode || "both", audio: e.audio ? e.audio : null, env: e.env || null, dur: e.dur ? +e.dur : undefined });
  }
  function onStep(sl, step) {
    const ch = cur(); if (!ch) return;
    const cues = (sl.cues || []).filter((c) => c.step === step);
    if (step === 0 && !cues.length) return;
    for (const c of cues) {
      const a = c.args || {};
      ch.release();
      if (a.expr) ch.setExpression(a.expr);
      if (a.act) {
        if (a.act === "point") {
          const p = (sl.pointer || []).filter((q) => q.step <= step).pop();
          if (p && p.x != null && !isNaN(p.x) && p.kind !== "hide") { const [sx, sy] = ASL.toStage(p.x, p.y); ch.play("point", { target: stageToChar(ch, sx, sy) }); }
          else ch.play("nod");
        } else ch.play(a.act);
      }
      if (a.say) buddySay(ch, { text: a.say, mode: a.mode || (ASL.state.tl.config || {}).sayMode || "both", audio: c.audio || null, env: c.env || null, dur: c.dur ? +c.dur : undefined });
    }
    if (!cues.length && step > 0) {
      // default reaction to a pointer step: glance / small nod
      ch.play("nod");
    }
  }
  ASL.onPointer = function (ev) {
    const ch = cur(); if (!ch || !ev) return;
    if (ch.action && ch.action.name === "point" && ev.x != null) {
      const [sx, sy] = ASL.toStage(ev.x, ev.y);
      const group = (ch.action.def && ch.action.def.aim) || "armR";   // 指す腕はキャラクターの定義に従う (エムシップは杖を持つ armL)
      ch.aimTarget = { group: group, x: stageToChar(ch, sx, sy)[0], y: stageToChar(ch, sx, sy)[1] };
    }
  };
  ASL.onFrame = function (dt) { for (const k of Object.keys(C.chars)) if (C.chars[k].visible) C.chars[k].update(dt); };

  // ---------- from MATLAB: "act" {actions:[...]}, "say" {char, text, mode, audio, env, dur} ----------
  ASL.onAct = function (d) {
    const list = Array.isArray(d.actions) ? d.actions : (d.actions ? [d.actions] : [d]);
    for (const a of list) {
      const ch = (a.char && C.chars[a.char]) || cur(); if (!ch) continue;
      switch (a.type) {
        case "setExpression": ch.setExpression(a.expr || "neutral"); break;
        case "gesture": case "action": if (a.name === "point" && a.target) { const [sx, sy] = ASL.toStage(a.target[0], a.target[1]); ch.play("point", { target: stageToChar(ch, sx, sy) }); } else ch.play(a.name); break;   // 位置はスライドの割合 (ほかと同じ)
        case "release": ch.release(); break;
        case "lookAt": ch.lookAt(a.target); break;
        case "bubble": ch.showBubble(a.text || "", a.dur || 3); break;
        case "say": buddySay(ch, a); break;
        case "show": ch.setVisible(true); if (!C.cast) C.active = a.char || C.active; break;
        case "hide": ch.setVisible(false); break;
        case "place": { const cc = C.charCfg[a.char || C.active]; if (!cc || ch.voiceOnly) break; if (a.pos) cc.pos = a.pos; if (a.scale) cc.scale = a.scale; place(ch, cc.pos, cc.scale); break; }
      }
    }
  };
  ASL.onSay = function (d) { const ch = (d.char && C.chars[d.char]) || cur(); if (ch) buddySay(ch, d); };
  ASL.toggleChars = function () {
    C.visible = !C.visible;
    for (const k of Object.keys(C.chars)) C.chars[k].setVisible(C.cast ? shown(k) : C.visible && k === C.active);
  };
  // プラグインとして登録 (viewer.js がナレーションの前に呼ぶ。キャラクターの包みは onTimeline で読む)
  ASL.plugins.register("cast", () => ({
    onTimeline, onSlide, onStep,
    probe: () => {
      const ch = cur(), m = C.main();
      return { chars: Object.keys(C.chars).length, active: C.active, visible: !!(ch && ch.visible), expr: ch ? ch.expr || "" : "",
        main: C.cast ? C.cast.main : null, buddy: C.cast ? C.cast.buddy : null, mainVisible: !!(C.cast && m && m.visible),
        mainVoiceOnly: !!(m && m.voiceOnly), buddyVoiceOnly: !!(ch && ch.voiceOnly),
        mainMouth: (m && m.variant && m.variant.mouth) || "", buddyMouth: (ch && ch.variant && ch.variant.mouth) || "" };   // 口の形 (録画で口が動くかの確かめ)
    }
  }));
  ASL.debugExpr = function (n) { const ch = cur(); if (!ch) return; const names = Object.keys(ch.pkg.expressions || {}); ch.setExpression(names[(n - 1) % names.length]); };
})();
