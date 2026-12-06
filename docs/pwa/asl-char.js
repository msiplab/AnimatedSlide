/* AnimatedSlide character renderer (shared by the viewer and the drawing pad).
   A character is a package: character.json + transparent PNG parts drawn on one common canvas.
   Layers are stacked <img> elements; the head group (head/brows/eyes/mouth/extra) and each arm have
   their own pivot so actions (nod, wave, point...) can rotate them. Idle motion (blink, breathe, sway)
   and lip-sync (envelope array or talking cycle) run in update(dt) which the host calls every frame.   */
(function () {
  "use strict";
  const ASL = (window.ASL = window.ASL || {});
  const res = (p) => (ASL.res ? ASL.res(p) : p);   // standalone / PWA では埋め込みの URL に置き換える (viewer.js の ASL.res。パッドでは素通し)
  // 再生の速度 (見る人が < > か右上の「×1」で選ぶ。asl-narr.js の ASL.narr.rate。0.44.0): 声は audio.playbackRate (高さは変えない)、
  // 時計 (言い始めからの時間・保険の待ち) はその速さで進める
  const rateNow = () => { const r = ASL.narr ? +ASL.narr.rate : 1; return r > 0 ? r : 1; };
  ASL.applyRate = function (a) {
    if (!a) return;
    const r = rateNow();
    try { a.defaultPlaybackRate = r; a.playbackRate = r; if ("preservesPitch" in a) a.preservesPitch = true; } catch (e) { /* ignore */ }
  };

  const HEAD_GROUP = ["head", "brows", "eyes", "nose", "mouth", "extra"];
  const DEFAULT_LAYERS = ["body", "armL", "head", "brows", "eyes", "mouth", "armR", "extra"];

  ASL.defaultCharacterJson = function (id, name) {
    return {
      id: id, name: name || id, version: 1, canvas: [600, 800], feet: [300, 790],
      layers: DEFAULT_LAYERS.slice(),
      pivots: { head: [300, 420], armL: [205, 450], armR: [395, 450], body: [300, 790] },
      parts: {},
      expressions: {
        neutral:   { eyes: "open",   mouth: "closed", brows: "neutral", extra: "none" },
        happy:     { eyes: "happy",  mouth: "smile",  brows: "up",      extra: "none" },
        surprised: { eyes: "open",   mouth: "open",   brows: "up",      extra: "sweat" },
        thinking:  { eyes: "open",   mouth: "closed", brows: "down",    extra: "note" },
        sad:       { eyes: "closed", mouth: "closed", brows: "down",    extra: "none" },
        excited:   { eyes: "happy",  mouth: "open",   brows: "up",      extra: "none" },
        confused:  { eyes: "open",   mouth: "half",   brows: "down",    extra: "sweat" }
      },
      actions: {
        nod:   { dur: 0.6, kf: [{ t: 0, head: { dy: 0 } }, { t: 0.4, head: { dy: 14, rot: 4 } }, { t: 1, head: { dy: 0, rot: 0 } }] },
        tilt:  { dur: 0.6, hold: true, kf: [{ t: 0, head: { rot: 0 } }, { t: 1, head: { rot: -9 } }] },
        wave:  { dur: 1.4, set: { armL: "wave" }, repeat: 2, kf: [{ t: 0, armL: { rot: 0 } }, { t: 0.5, armL: { rot: 22 } }, { t: 1, armL: { rot: 0 } }] },
        point: { dur: 0.4, set: { armR: "point" }, aim: "armR", hold: true, kf: [{ t: 0, armR: { rot: 0 } }, { t: 1, armR: { rot: 0 } }] },
        raise: { dur: 0.5, set: { armL: "wave" }, hold: true, kf: [{ t: 0, armL: { rot: 0 } }, { t: 1, armL: { rot: 35 } }] },
        bow:   { dur: 1.6, kf: [{ t: 0, body: { rot: 0 } }, { t: 0.35, body: { rot: 14 } }, { t: 0.7, body: { rot: 14 } }, { t: 1, body: { rot: 0 } }] },
        lean:  { dur: 0.7, hold: true, kf: [{ t: 0, body: { rot: 0 } }, { t: 1, body: { rot: -5 } }] },
        shrug: { dur: 0.9, kf: [{ t: 0, body: { dy: 0 } }, { t: 0.4, body: { dy: -12 }, head: { rot: 6 } }, { t: 1, body: { dy: 0 }, head: { rot: 0 } }] },
        jump:  { dur: 0.7, kf: [{ t: 0, body: { dy: 0 } }, { t: 0.5, body: { dy: -40 } }, { t: 1, body: { dy: 0 } }] },
        // 体全体を使う大きな動き (重要なポイントなど)
        cheer: { dur: 1.6, set: { armL: "wave" }, kf: [{ t: 0, body: { dy: 0, rot: 0 } }, { t: 0.2, body: { dy: -60, rot: -6 } }, { t: 0.4, body: { dy: 0, rot: 0 } }, { t: 0.6, body: { dy: -45, rot: 6 } }, { t: 0.8, body: { dy: 0, rot: 0 } }, { t: 1, body: { dy: 0, rot: 0 } }] },
        wiggle: { dur: 0.9, kf: [{ t: 0, body: { rot: 0 }, head: { rot: 0 } }, { t: 0.2, body: { rot: -10 }, head: { rot: 6 } }, { t: 0.4, body: { rot: 10 }, head: { rot: -6 } }, { t: 0.6, body: { rot: -8 }, head: { rot: 5 } }, { t: 0.8, body: { rot: 8 }, head: { rot: -4 } }, { t: 1, body: { rot: 0 }, head: { rot: 0 } }] },
        hop:   { dur: 1.2, kf: [{ t: 0, body: { dy: 0, sx: 1, sy: 1 } }, { t: 0.15, body: { dy: -50, sx: 0.96, sy: 1.06 } }, { t: 0.35, body: { dy: 0, sx: 1.06, sy: 0.94 } }, { t: 0.5, body: { dy: -30, sx: 0.98, sy: 1.03 } }, { t: 0.7, body: { dy: 0, sx: 1.04, sy: 0.96 } }, { t: 0.85, body: { dy: -14, sx: 1, sy: 1 } }, { t: 1, body: { dy: 0, sx: 1, sy: 1 } }] },
        pose:  { dur: 0.5, hold: true, set: { armL: "point" }, kf: [{ t: 0, body: { rot: 0, sx: 1, sy: 1 }, head: { rot: 0 } }, { t: 1, body: { rot: -8, sx: 1.06, sy: 1.06 }, head: { rot: 6 } }] }
      },
      idle: { blink: { every: [2.5, 6], dur: 0.13 }, breathe: { amp: 0.012, period: 3.4 }, sway: { amp: 1.2, period: 5.2 } },
      lipsync: { half: 0.12, open: 0.35 }
    };
  };

  function lerp(a, b, u) { return a + (b - a) * u; }
  function smooth(u) { u = Math.max(0, Math.min(1, u)); return u * u * (3 - 2 * u); }

  class Character {
    /* pkg: character.json object; base: URL prefix for part paths ("" for data URLs); el: container <div> */
    constructor(pkg, base, el) {
      this.pkg = pkg; this.base = base || ""; this.el = el;
      this.W = pkg.canvas ? pkg.canvas[0] : 600; this.H = pkg.canvas ? pkg.canvas[1] : 800;
      this.feet = pkg.feet || [this.W / 2, this.H - 10];
      // 地面 (影を落とす高さ)。絵の足の下の端が feet より上にあるキャラクター (エムシップは 660、feet は 790) は
      // character.json の ground で決める。無ければ feet。以前は feet に影を描いていて、足から離れて見えた
      this.groundY = pkg.ground || this.feet[1];
      this.pivots = Object.assign({ head: [this.W / 2, this.H * 0.52], armL: [this.W * 0.34, this.H * 0.56], armR: [this.W * 0.66, this.H * 0.56], body: this.feet }, pkg.pivots || {});
      this.layers = pkg.layers || DEFAULT_LAYERS;
      this.variant = {};        // current variant name per layer
      this.imgs = {};           // layer -> <img>
      this.groups = {};         // group name -> <div>
      this.expr = "neutral";
      this.action = null; this.hold = {}; this.aimTarget = null;
      this.blinkT = 0; this.blinkNext = 3; this.blinking = false;
      this.t = 0; this.visible = true;
      this.talk = null;         // {audio, env, t0, dur, mode}
      this.bubbleEl = null; this.bubbleTimer = null;
      this.onSayEnd = null;
      this.pos = { x: 0, y: 0, scale: 1, mirror: false }; // set by host
      this.build();
    }

    build() {
      this.el.innerHTML = "";
      this.el.classList.add("char");
      this.el.style.width = this.W + "px"; this.el.style.height = this.H + "px";
      // 体の後ろの明るい楕円 (縁をぼかす)。黒帯や暗いスライドの上でも濃い線のキャラクターが沈まないように。
      // 発表画面だけ (timeline の config.charBackdrop が "off" でなければ)。パッドには出さない
      const tlc = (window.ASL && ASL.state && ASL.state.tl && ASL.state.tl.config) || null;
      if (tlc && tlc.charBackdrop !== "off") {
        this.backdrop = document.createElement("div"); this.backdrop.className = "char-backdrop";
        // 頭の上 (canvas の 10%) から地面の少し下までの楕円 (体の範囲に合わせる。地面が上にあるキャラクターでも下に余らない)
        const bTop = this.H * 0.10, bBottom = this.groundY + this.H * 0.06;
        this.backdrop.style.cssText = "position:absolute;left:" + (this.W * 0.02) + "px;top:" + bTop + "px;width:" + (this.W * 0.96) + "px;height:" + (bBottom - bTop) + "px;border-radius:50%;" +
          "background:radial-gradient(ellipse at center, rgba(255,255,255,0.92) 0%, rgba(255,255,255,0.80) 38%, rgba(255,255,255,0.35) 58%, rgba(255,255,255,0) 71%);pointer-events:none;";
        this.el.appendChild(this.backdrop);
      }
      // 足元のぼやっとした影 (キャラクターが浮いて見える)。root の外に置くので、跳んでも影は床に残る
      this.ground = document.createElement("div"); this.ground.className = "char-ground";
      this.ground.style.cssText = "position:absolute;left:" + (this.feet[0] - 170) + "px;top:" + (this.groundY - 34) + "px;width:340px;height:68px;border-radius:50%;" +
        "background:radial-gradient(ellipse at center, rgba(0,0,0,0.30) 0%, rgba(0,0,0,0.16) 45%, rgba(0,0,0,0) 72%);pointer-events:none;";
      this.el.appendChild(this.ground);
      this.root = document.createElement("div"); this.root.className = "char-root";
      this.root.style.cssText = "position:absolute;left:0;top:0;width:" + this.W + "px;height:" + this.H + "px;transform-origin:" + this.pivots.body[0] + "px " + this.pivots.body[1] + "px;";
      this.el.appendChild(this.root);
      const mk = (name, pivot) => {
        const g = document.createElement("div"); g.className = "char-group char-" + name;
        g.style.cssText = "position:absolute;left:0;top:0;width:" + this.W + "px;height:" + this.H + "px;transform-origin:" + pivot[0] + "px " + pivot[1] + "px;";
        this.root.appendChild(g); this.groups[name] = g; return g;
      };
      const custom = this.pkg.groups || {};          // character.json で層のグループを指定できる
      for (const layer of this.layers) {
        let gname = custom[layer] || "";
        if (!gname) {
          gname = "body";
          if (HEAD_GROUP.includes(layer)) gname = "head"; else if (layer === "armL" || layer === "armR") gname = layer;
        }
        if (!this.groups[gname]) mk(gname, this.pivots[gname] || this.feet);
        const img = document.createElement("img");
        img.className = "char-layer char-layer-" + layer; img.draggable = false;
        img.style.cssText = "position:absolute;left:0;top:0;width:" + this.W + "px;height:" + this.H + "px;transition:opacity 0.12s;";
        this.groups[gname].appendChild(img);
        this.imgs[layer] = img;
      }
      this.setExpression("neutral", true);
    }

    partUrl(layer, variant) {
      const p = this.pkg.parts ? this.pkg.parts[layer] : null;
      if (!p) return "";
      let src = typeof p === "string" ? p : (p[variant] !== undefined ? p[variant] : (p[this.baseVariant(layer)] || ""));
      if (!src) return "";
      if (/^(data:|blob:|https?:)/.test(src)) return src;
      return res(this.base + src);
    }
    baseVariant(layer) {
      const p = this.pkg.parts ? this.pkg.parts[layer] : null;
      if (!p || typeof p === "string") return "";
      const order = { eyes: ["open"], mouth: ["closed"], brows: ["neutral"], armL: ["down"], armR: ["down"], extra: ["none"] }[layer] || [];
      for (const v of order) if (p[v]) return v;
      return Object.keys(p)[0] || "";
    }
    hasVariant(layer, variant) {
      const p = this.pkg.parts ? this.pkg.parts[layer] : null;
      return !!(p && typeof p === "object" && p[variant]);
    }
    setVariant(layer, variant) {
      if (!this.imgs[layer]) return;
      const p = this.pkg.parts ? this.pkg.parts[layer] : null;
      if (typeof p === "string") {                       // single image (body / head): always shown
        if (!p) { this.imgs[layer].style.opacity = "0"; return; }
        const u = res(/^(data:|blob:|https?:)/.test(p) ? p : this.base + p);
        if (this.imgs[layer].getAttribute("src") !== u) this.imgs[layer].src = u;
        this.imgs[layer].style.opacity = "1"; this.variant[layer] = ""; return;
      }
      if (variant === "none" || variant === "") { this.imgs[layer].style.opacity = "0"; this.variant[layer] = variant; return; }
      const url = this.partUrl(layer, variant);
      this.variant[layer] = variant;
      if (!url) { this.imgs[layer].style.opacity = "0"; return; }
      if (this.imgs[layer].getAttribute("src") !== url) this.imgs[layer].src = url;
      this.imgs[layer].style.opacity = "1";
    }

    setExpression(name, immediate) {
      const ex = (this.pkg.expressions || {})[name] || (this.pkg.expressions || {}).neutral || {};
      this.expr = name;
      for (const layer of this.layers) {
        if (layer === "body" || layer === "head" || layer === "armL" || layer === "armR") {
          if (!this.variant[layer] || !this.hold[layer]) this.setVariant(layer, this.hold[layer] || this.baseVariant(layer) || "");
          continue;
        }
        const v = ex[layer] !== undefined ? ex[layer] : this.baseVariant(layer);
        this.setVariant(layer, v);
      }
      this.exprEyes = ex.eyes || this.baseVariant("eyes");
      this.exprMouth = ex.mouth || this.baseVariant("mouth");
    }

    play(name, opts) {
      const a = (this.pkg.actions || {})[name];
      if (!a) return false;
      opts = opts || {};
      this.action = { name: name, def: a, t: 0, dur: a.dur || 0.6, repeat: a.repeat || 1, hold: !!a.hold, done: false };
      if (a.set) for (const k in a.set) { this.setVariant(k, a.set[k]); this.hold[k] = a.set[k]; }
      if (a.aim && opts.target) this.aimTarget = { group: a.aim, x: opts.target[0], y: opts.target[1] };
      return true;
    }
    release() {
      // end held actions (point/tilt/raise) and go back to base variants
      this.action = null; this.aimTarget = null;
      for (const k in this.hold) this.setVariant(k, this.baseVariant(k) || "");
      this.hold = {};
      this.pose = {};
    }
    lookAt(target) { this.look = target; }

    say(o) {
      /* o: {text, mode: "tts"|"bubble"|"both", audio: url, env: [..], dur: sec, still: 口を動かさない, onEnd} */
      o = o || {};
      const mode = o.mode || "both";
      // 始める前 (「クリックして始めます」の間) のセリフは、始めたときまで取っておく。前は 1 枚目の @say が始める前に鳴り、
      // 始めた直後の代理モードの読み上げと声が重なった (Windows で発覚)。パッドなど発表画面でないところ (tl が無い) は今までどおり
      if (!o.fromNarration && ASL.state && ASL.state.tl && !ASL.state.started && ASL.narr && ASL.narr.hold) { ASL.narr.hold(this, o); return; }
      // 代理モードで読み上げ中なら、ほかのセリフ (@say・@cue の say・相棒の返事) は読み終えてから順に言う (声がかぶらないように)
      if (!o.fromNarration && ASL.narr && ASL.narr.running && ASL.narr.enqueue) { ASL.narr.enqueue(this, o); return; }
      // 専門用語 (英字の語・長いカタカナ) を言うときは「きりっ」「きらきら」の目 (keen) に誇張する。言い終えたら元の表情
      if (o.text && (this.pkg.expressions || {}).keen && /[A-Za-z]{3,}|[ァ-ヶー]{4,}/.test(o.text) && this.expr !== "keen") {
        this.keenPrev = this.expr || "neutral"; this.setExpression("keen");
      }
      if (o.text && mode !== "tts") this.showBubble(o.text, o.dur || Math.max(2.5, 0.12 * o.text.length + 1));
      const off = Math.max(0, +o.offset || 0);         // 途中から (段階の印の時刻。0.36.0)。言い始めの時刻をその分さかのぼらせる
      const R = rateNow();                             // 再生の速度 (0.44.0)。t0・dur は実時間 (声の秒 ÷ R)
      this.talk = { t0: performance.now() - off * 1000 / R, dur: (o.dur || Math.max(1.5, 0.11 * (o.text || "").length)) * 1000 / R, env: o.env || null, audio: null, onEnd: o.onEnd || null, guard: 0, still: !!o.still, rate: R };
      if (o.audio && mode !== "bubble" && this.audioEl) {
        const a = this.audioEl, talk = this.talk;
        try {
          a.pause(); a.src = res(o.audio); a.currentTime = off; ASL.applyRate(a);   // src を替えると playbackRate が既定に戻るブラウザがあるので毎回
          const p = a.play();
          if (p && p.catch) p.catch(() => { /* autoplay blocked: keep talking cycle */ });
          this.talk.audio = a;
          a.onended = () => { if (this.talk === talk) this.endTalk(); };   // 後の吹き出しだけのセリフを、前の音の終わりで消さない
          // 音の出ない PC では ended が来ないので、長さが分かり次第それだけ待って終える (待たせたセリフが詰まらないように)
          const arm = (sec) => { clearTimeout(talk.guard); talk.guard = setTimeout(() => { if (this.talk === talk) this.endTalk(); }, (sec / R + 0.6) * 1000); };
          arm(Math.max(1, (o.dur || Math.max(3, 0.11 * (o.text || "").length + 2)) - off));
          a.onloadedmetadata = () => {
            if (off > 0 && Math.abs(a.currentTime - off) > 0.2) a.currentTime = off;   // 読み込む前の currentTime が効かないブラウザに
            ASL.applyRate(a);
            if (this.talk === talk && isFinite(a.duration) && a.duration > 0) arm(Math.max(1, a.duration - off));
          };
          if (ASL.send) ASL.send("sayStart", { audio: o.audio, dur: o.dur || 0 });   // 録画の音声トラック用 (asl.recordPresentation)
        } catch (e) { /* ignore */ }
      }
    }
    stopTalk() {                                       // 途中でやめる (手動で送ったとき)
      if (this.talk && this.talk.audio) { try { this.talk.audio.pause(); } catch (e) { /* ignore */ } }
      if (this.talk) { this.talk.onEnd = null; this.endTalk(); }
    }
    endTalk() {
      if (!this.talk) return;
      const cb = this.talk.onEnd; clearTimeout(this.talk.guard); this.talk = null;
      if (this.keenPrev !== undefined) { const p = this.keenPrev; this.keenPrev = undefined; if (this.expr === "keen") this.setExpression(p); }
      this.setVariant("mouth", this.exprMouth || this.baseVariant("mouth"));
      if (cb) cb();
      if (this.onSayEnd) this.onSayEnd();
    }
    showBubble(text, dur) {
      if (!this.bubbleHost || this.visible === false) return;        // 隠したキャラクターの吹き出しは出さない
      if (!this.bubbleEl) { this.bubbleEl = document.createElement("div"); this.bubbleEl.className = "bubble"; this.bubbleHost.appendChild(this.bubbleEl); }
      const b = this.bubbleEl;
      b.textContent = text; b.classList.add("on");
      b.classList.toggle("tail-right", !this.bubbleLeft); b.classList.toggle("tail-left", !!this.bubbleLeft);
      clearTimeout(this.bubbleTimer);
      this.bubbleTimer = setTimeout(() => b.classList.remove("on"), dur * 1000);
      this.placeBubble();
    }
    hideBubble() { if (this.bubbleEl) this.bubbleEl.classList.remove("on"); }
    placeBubble() {
      if (!this.bubbleEl || !this.placeBubbleFn) return;
      this.placeBubbleFn(this.bubbleEl);
    }

    update(dt) {
      this.t += dt;
      const idle = this.pkg.idle || {};
      // --- blink ---
      if (idle.blink && this.hasVariant("eyes", "closed") && !(this.exprEyes === "closed")) {
        this.blinkT += dt;
        if (!this.blinking && this.blinkT > this.blinkNext) { this.blinking = true; this.blinkT = 0; this.setVariant("eyes", "closed"); }
        else if (this.blinking && this.blinkT > (idle.blink.dur || 0.13)) {
          this.blinking = false; this.blinkT = 0; const e = idle.blink.every || [2.5, 6];
          this.blinkNext = e[0] + Math.random() * (e[1] - e[0]); this.setVariant("eyes", this.exprEyes || "open");
        }
      }
      // --- mark animation (frame sequence from character.json markAnim) ---
      const ma = this.pkg.markAnim;
      if (ma && ma.layer && this.imgs[ma.layer]) {
        const delays = ma.delays && ma.delays.length ? ma.delays : null;
        const n = ma.frames || (delays ? delays.length : 1);
        let speed = ma.speed || 1;
        if (this.action && this.action.def.markCycle) speed = 0;   // during "spin" the cycle is driven below
        this.markT = (this.markT || 0) + dt * speed + (this.markBoost || 0);
        this.markBoost = 0;
        let total = 0;
        if (delays) { for (const d of delays) total += d; } else total = n * (ma.frameSec || 0.1);
        let t = ((this.markT % total) + total) % total, idx = 0;
        if (delays) { for (let i = 0; i < n; i++) { if (t < delays[i]) { idx = i; break; } t -= delays[i]; idx = i; } }
        else idx = Math.floor(t / (ma.frameSec || 0.1)) % n;
        const v = "f" + String(idx).padStart(2, "0");
        if (this.variant[ma.layer] !== v) this.setVariant(ma.layer, v);
      }
      // --- talking mouth ---
      if (this.talk) {
        const now = performance.now();
        let level = null;
        if (this.talk.env && this.talk.env.length) {
          // 音が実際に鳴っていればその位置、鳴っていなければ (自動再生の制限で play() が断られた・音の出ない PC。
          // 録画は MATLAB から始めるので断られ、口が閉じたままだった) 言い始めからの時間で包絡線を読む
          const a = this.talk.audio;
          const t = a && !a.paused && a.currentTime > 0 ? a.currentTime : (now - this.talk.t0) / 1000 * (this.talk.rate || 1);
          const i = Math.floor(t * 50);
          level = i < this.talk.env.length ? this.talk.env[Math.max(0, i)] || 0 : 0;
          if (!a && now - this.talk.t0 >= this.talk.dur) this.endTalk();
        } else if (!this.talk.audio) {
          const u = (now - this.talk.t0) / this.talk.dur;
          if (u >= 1) { this.endTalk(); }
          else level = 0.5 + 0.5 * Math.sin(now / 90) * Math.sin(now / 230);
        }
        if (level !== null && this.talk && !this.talk.still) {
          const ls = this.pkg.lipsync || { half: 0.12, open: 0.35 };
          const v = level > ls.open ? "open" : level > ls.half ? "half" : "closed";
          const mv = this.hasVariant("mouth", v) ? v : (v === "half" && this.hasVariant("mouth", "open") ? "open" : (this.exprMouth || this.baseVariant("mouth")));
          this.setVariant("mouth", mv);
        }
      }
      // --- action keyframes ---
      let pose = {};
      for (const g of Object.keys(this.groups)) pose[g] = { rot: 0, dx: 0, dy: 0, sx: 1, sy: 1 };
      if (this.action) {
        const A = this.action; A.t += dt;
        const total = A.dur * A.repeat;
        if (A.def.markCycle && this.pkg.markAnim) {
          // "spin": run the mark animation through markCycle full cycles during the action
          const ma = this.pkg.markAnim; let cyc = 0;
          if (ma.delays && ma.delays.length) { for (const d of ma.delays) cyc += d; } else cyc = (ma.frames || 16) * (ma.frameSec || 0.1);
          this.markBoost = (this.markBoost || 0) + dt * (cyc * A.def.markCycle / A.dur);
        }
        let u = A.t / A.dur; if (A.t >= total) { u = A.hold ? 1 : 0; if (!A.hold) { this.action = null; for (const k in (A.def.set || {})) { this.setVariant(k, this.baseVariant(k) || ""); delete this.hold[k]; } } }
        else u = u - Math.floor(u);
        if (A.def.kf) {
          const kf = A.def.kf;
          let a = kf[0], b = kf[kf.length - 1];
          for (let i = 0; i < kf.length - 1; i++) if (u >= kf[i].t && u <= kf[i + 1].t) { a = kf[i]; b = kf[i + 1]; break; }
          const w = (b.t === a.t) ? 1 : smooth((u - a.t) / (b.t - a.t));
          for (const g of Object.keys(pose)) {
            const ka = a[g] || {}, kb = b[g] || {};
            for (const key of ["rot", "dx", "dy", "sx", "sy"]) {
              if (ka[key] !== undefined || kb[key] !== undefined) {
                const va = ka[key] !== undefined ? ka[key] : (key === "sx" || key === "sy" ? 1 : 0);
                const vb = kb[key] !== undefined ? kb[key] : (key === "sx" || key === "sy" ? 1 : 0);
                pose[g][key] = lerp(va, vb, w);
              }
            }
          }
        }
      }
      // --- aim an arm at a target (stage px, relative to character box) ---
      if (this.aimTarget && this.groups[this.aimTarget.group]) {
        const pv = this.pivots[this.aimTarget.group];
        const dx = this.aimTarget.x - pv[0], dy = this.aimTarget.y - pv[1];
        // the "point" part is drawn facing pkg.pointDir (deg; 0 = right, -90 = up; default -45 = up-right):
        // rotate the arm so that direction faces the target. Mirrored characters face 180 - pointDir.
        const ang = Math.atan2(dy, dx) * 180 / Math.PI;    // 0 = right, -90 = up
        const def = (this.pkg.pointDir != null) ? +this.pkg.pointDir : -45;
        let rot = this.pos.mirror ? -(ang - (180 - def)) : (ang - def);
        rot = ((rot + 180) % 360 + 360) % 360 - 180;         // -180..180
        if (this.aimTarget.group === "armL") rot = -rot;    // applyPose は左腕の rot を反転する (内向きが正)
        pose[this.aimTarget.group].rot = Math.max(-170, Math.min(170, rot));
      }
      // --- idle ---
      if (idle.breathe && pose.body) { const s = 1 + (idle.breathe.amp || 0.012) * Math.sin(2 * Math.PI * this.t / (idle.breathe.period || 3.4)); pose.body.sy *= s; pose.body.sx *= 1 + (s - 1) * 0.3; }
      if (idle.sway && pose.body) pose.body.rot += (idle.sway.amp || 1.2) * Math.sin(2 * Math.PI * this.t / (idle.sway.period || 5.2));
      if (idle.spin) {
        // 指定したグループがゆっくり回り続ける (ロゴのマークの 3 面。位相をずらすと立方体に見える瞬間ができる)
        const list = Array.isArray(idle.spin) ? idle.spin : [idle.spin];
        for (const s of list) {
          const g = s.group || "mark";
          if (pose[g]) pose[g].rot += (s.phase || 0) + 360 * this.t / (s.period || 20);
        }
      }
      if (this.look && typeof this.look === "object" && pose.head) { pose.head.rot += Math.max(-6, Math.min(6, (this.look.x - 0.5) * 8)); }
      // --- apply ---
      this.applyPose(pose);
    }
    applyPose(p) {
      for (const name of Object.keys(this.groups)) {
        const g = this.groups[name], v = p[name];
        if (!g || !v) continue;
        if (name === "body") continue;                  // body は root に掛ける (全体が動く)
        const rot = (name === "armL") ? -v.rot : v.rot;  // 左腕は内向きが正
        g.style.transform = "translate(" + v.dx + "px," + v.dy + "px) rotate(" + rot + "deg) scale(" + v.sx + "," + v.sy + ")";
      }
      const b = p.body || { dx: 0, dy: 0, rot: 0, sx: 1, sy: 1 };
      this.root.style.transform = "translate(" + b.dx + "px," + b.dy + "px) rotate(" + b.rot + "deg) scale(" + b.sx + "," + b.sy + ")";
    }
    setVisible(on) { this.visible = on; this.el.style.display = on ? "" : "none"; if (!on) this.hideBubble(); }
    // 左右を反転して立つとき (2 人の舞台で左)、包みの noMirror の層 (エムシップの目の S と口の P、体の MSIP のロゴなど) だけは
    // 元の向きのまま描く: その層を軸 (包みの mirrorAxis[層]。無ければキャンバスの中央) でもう一度反転する (0.29.0)。
    // 軸をその層の絵の中心にすると、絵は反転した体の上の、鏡に映した位置に元の向きで載る (0.33.0)。中心は絵の外枠ではなく、
    // 動かない点で測る: ミッピーのロゴは 3 つのひし形がそれぞれの中心で回り、ロゴの中心は x = 300 で動かない (0.45.2)
    setFlip(flip) {
      const axis = this.pkg.mirrorAxis || {};
      for (const layer of (this.pkg.noMirror || [])) {
        const img = this.imgs[layer]; if (!img) continue;
        img.style.transformOrigin = (axis[layer] !== undefined ? +axis[layer] : this.W / 2) + "px 0";
        img.style.transform = flip ? "scaleX(-1)" : "";
      }
    }
  }

  ASL.Character = Character;
  ASL.renderers = Object.assign(ASL.renderers || {}, { layered: Character });   // キャラクターの描き方 (character.json の renderer。既定 layered)
  ASL.HEAD_GROUP = HEAD_GROUP;
  ASL.DEFAULT_LAYERS = DEFAULT_LAYERS;
})();
