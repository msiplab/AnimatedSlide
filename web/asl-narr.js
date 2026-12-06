/* Narration: when timeline.config.narrator === "character", the character reads each slide's lines
   (pre-synthesized in MATLAB: slide.narration = {audio, env, dur, marks[], text, sub{ja,en}}).
   Steps advance at marks[i] seconds; after the audio ends (+ gap) the next slide follows (narrationAuto).
   A manual key within the slide (→ ← or a dot of the step indicator) replays from that step's mark (0.36.0); past the last mark
   (quiz / summary steps) it stops the narration as before. Narration resumes on the next slide.
   N toggles narration on/off. Subtitles (S key) show the text in config.subLangs.                          */
(function () {
  "use strict";
  const ASL = window.ASL;
  const N = { on: false, auto: true, gap: 1.0, lock: false, skip: false, timers: [], slide: 0, running: false, lastK: 0, queue: [], gen: 0, prestart: [], subTimers: [], subGen: 0, rate: 1 };
  ASL.narr = N;
  // gen: begin のたびに進める印。timer や await の続きは、印が変わっていたら (別のスライド・別の資料・手動の操作) 何もしない
  const alive = (g, k) => g === N.gen && ASL.state.slide === k && (ASL.state.gen || 0) === (N.docGen || 0);

  function cfg() { return (ASL.state.tl && ASL.state.tl.config) || {}; }
  function cur() { const c = ASL.cast; return c && c.active ? c.chars[c.active] : null; }
  // ナレーションを読む人: 2 人の舞台 (config.cast、0.23.0) ならメイン (いなければ null = 声だけ、相棒は口を動かさない)、1 人なら今のキャラクター
  function reader() { const c = ASL.cast; return c && c.narrator ? c.narrator() : cur(); }
  const twoStage = () => !!(ASL.cast && ASL.cast.cast);
  function clearTimers() { for (const t of N.timers) clearTimeout(t); N.timers = []; }

  // 長い字幕を上限の文字数で分ける。規則は SlideCore の slc.splitSubtitle と同じ (直すときは両方を直す)。
  // 日本語は 。！？!? で文に分け (末尾の 。 は外す)、上限を超える文は上限内の最後の 、 か上限の文字数で切る。
  // 英語は . ! ? と空白で文に分け、上限を超える文は上限内の最後の , ; : の後か、最後の空白で切る (単語は分けない)
  function splitSub(text, max, lang) {
    const out = [];
    text = String(text || "").trim(); max = +max;
    if (!text) return out;
    if (!(max > 0)) return [text];
    if (lang === "en") {
      // 後読み (?<=…) は iOS 16.3 までの WebKit (iPhone の Safari・Edge) で構文エラーになり、ページ全体が動かないので使わない
      for (let s of text.replace(/([.!?])\s+/g, "$1\u0000").split("\u0000").map((x) => x.trim()).filter(Boolean)) {
        while (s.length > max) {
          const head = s.slice(0, max);
          let cut = -1;
          for (let i = head.length - 1; i >= 0; i--) if (",;:".includes(head[i]) && (i === head.length - 1 || head[i + 1] === " ")) { cut = i + 1; break; }
          if (cut < 0 || cut < max / 3) cut = s[max] === " " ? max : head.lastIndexOf(" ");
          if (!(cut >= 1)) cut = max;
          out.push(s.slice(0, cut).trim()); s = s.slice(cut).trim();
        }
        if (s) out.push(s);
      }
      return out;
    }
    for (const m of text.match(/[^。！？!?]+[。！？!?]*/g) || []) {
      let s = m.trim().replace(/。+$/, "").trim();
      while (s.length > max) {
        let cut = s.slice(0, max).lastIndexOf("、") + 1;
        if (cut < 2) cut = softCut(s, max);
        out.push(s.slice(0, cut).trim()); s = s.slice(cut).trim();
      }
      if (s) out.push(s);
    }
    return out;
  }
  // 「、」で切れないとき: 上限内の最後の空白の前 (文の中の英単語を切らない)。無ければ上限の文字数。
  // そこが英数字の語の途中なら語の前まで戻し、戻ると短すぎる (上限の 1/3 未満) なら語の終わりまで延ばす
  function softCut(s, max) {
    const sp = s.slice(0, max).lastIndexOf(" ");
    if (sp >= 0 && sp >= max / 3) return sp;
    let cut = max;
    const w = (ch) => /[A-Za-z0-9]/.test(ch || "");
    if (s.length > cut && w(s[cut - 1]) && w(s[cut])) {
      let b = cut; while (b > 0 && w(s[b - 1])) b--;
      if (b >= max / 3) cut = b; else while (cut < s.length && w(s[cut])) cut++;
    }
    return cut;
  }
  ASL.splitSub = splitSub;
  // 分けた字幕を時刻に合わせて替える。lists は言語ごとの [{s, t}] (t = 出し始める秒)。各言語の「いまの 1 枚」を並べて出す
  // 字幕の言語: 見る人が A キーで選んだもの (ASL.subLangs。0.43.0)、無ければ設定の［字幕の言語］
  const subLangs = () => String(ASL.subLangs ? ASL.subLangs() : (cfg().subLangs || "none"));
  // langs を渡すと (lists と同じ並びの言語)、出すたびに今の字幕の言語のものだけを並べる (読んでいる途中で言語を替えられる)
  // rate: 再生の速度 (読み上げの字幕だけ。声の秒 ÷ rate の実時間で替える。0.44.0)
  function playSubs(lists, timers, ok, off, langs, rate) {  // off: 途中 (段階の印の時刻) から読むときの始めの秒
    off = +off || 0; rate = +rate > 0 ? +rate : 1;
    const at = (T) => lists.filter((L, i) => !langs || subLangs().includes(langs[i]))
      .map((L) => { let c = L.length ? L[0].s : ""; for (const x of L) if (+x.t <= T) c = x.s; return c; }).filter(Boolean).join("\n");
    let now = off;
    if (langs) N.subShow = () => at(now);
    ASL.setSubtitle(at(off));
    const times = [...new Set(lists.flatMap((L) => L.map((x) => +x.t)).filter((t) => t > off))].sort((a, b) => a - b);
    for (const T of times) timers.push(setTimeout(() => { if (ok()) { now = T; ASL.setSubtitle(at(T)); } }, (T - off) * 1000 / rate));
  }
  function clearSubTimers() { for (const t of N.subTimers) clearTimeout(t); N.subTimers = []; N.subGen++; }
  // 読み上げの字幕: MATLAB が分けて時刻を付けたもの (nar.subs)。無い (古い資料・上限が 0) ときはセリフ全体を 1 つ
  function narrationSubs(nar, g, k, off) {
    if (!ASL.setSubtitle) return;
    if (!nar.subs) { N.subShow = () => subtitleText(nar); ASL.setSubtitle(subtitleText(nar)); return; }
    const langs = ["ja", "en"].filter((l) => nar.subs[l]);
    const lists = langs.map((l) => [].concat(nar.subs[l]).filter((x) => x && x.s));
    playSubs(lists, N.timers, () => N.running && alive(g, k), off, langs, N.rate);
  }
  // 見る人が字幕の言語を替えた (viewer.js の ASL.cycleSubLang): 読んでいる間はいまの字幕を出し直し、読んでいなければ台本の字幕を出し直す
  ASL.onSubLang = function () {
    if (!ASL.setSubtitle) return;
    if (N.running) { if (N.subShow) ASL.setSubtitle(N.subShow()); return; }
    const tl = ASL.state.tl, sl = tl ? tl.slides[ASL.state.slide - 1] : null;
    scriptSubtitle(sl, ASL.state.step);
  };

  function subtitleText(nar) {
    const langs = subLangs();
    if (langs === "none" || !nar) return "";
    const parts = [];
    if (langs.includes("ja") && nar.sub && nar.sub.ja) parts.push(nar.sub.ja);
    if (langs.includes("en") && nar.sub && nar.sub.en) parts.push(nar.sub.en);
    return parts.join("\n");
  }

  // 読み上げ中に来たセリフは待たせて、読み終えてから順に言う
  N.enqueue = function (ch, o) {
    // 同じ人の同じセリフがもう待っていれば足さない (段階を行き来したときに 2 度言わないように)
    if (N.queue.some((q) => q.ch === ch && q.o.text === o.text && q.o.audio === o.audio)) return;
    N.queue.push({ ch: ch, o: o });
  };
  // 始める前に来たセリフ (asl-char.js の say が渡す)。始めたときに読み上げの待ち行列へ移す (onStarted)
  N.hold = function (ch, o) { N.prestart.push({ ch: ch, o: o }); };
  function drain(done) {
    const q = N.queue.shift();
    if (!q) { done(); return; }
    let fired = false;
    const next = () => { if (fired) return; fired = true; if (q.o.onEnd) q.o.onEnd(); drain(done); };
    q.ch.say(Object.assign({}, q.o, { fromNarration: true, onEnd: next }));
    // 念のための保険: セリフの長さ (無ければ文字数から) + 1 秒で必ず次へ (asl-char.js の guard が効かなかったとき)
    const sec = q.o.dur ? +q.o.dur : Math.max(1.5, 0.11 * (q.o.text || "").length);
    N.timers.push(setTimeout(next, (sec / N.rate + 1.0) * 1000));
  }
  function cancel() {
    clearTimers();
    N.gen++;
    N.queue = [];
    if (N.running) { const ch = reader(); if (ch && ch.stopTalk) ch.stopTalk(); }
    try { const a = document.getElementById("voice"); if (N.bare && a) { a.pause(); N.bare = false; } } catch (e) { /* ignore */ }
    N.running = false; N.subShow = null;
    clearSubTimers();
    if (ASL.setSubtitle) ASL.setSubtitle("");
  }
  N.cancel = cancel;
  // このスライドを読むか (代理モードで、セリフの声があり、始まっている)
  const willNarrate = (sl) => !!(N.on && sl && sl.narration && sl.narration.audio && ASL.state.started);
  N.willRead = willNarrate;                          // viewer.js の goto が、途中の段階から入るときに段階 0 にするかを聞く

  // viewer.js がスライドに入る最初に呼ぶ (プラグインの onSlide より前): 前の読み上げをやめ、読むなら「読み上げ中」にして
  // プラグイン (キャラクター) の @say を待たせる (前は読み上げが始まると @say が切られる・捨てられるかだった)
  ASL.onSlideBegin = function (sl) {
    if (!ASL.state.started) N.prestart = [];         // 始める前にスライドが変わったら、前のスライドのセリフは捨てる
    unpause();                                       // 止めている間に手でスライドを動かしたら、一時停止はやめる
    cancel();
    N.docGen = ASL.state.gen || 0;
    N.running = willNarrate(sl);
  };

  // from: 段階 from の印の時刻から読む (手で段階を動かしたとき。右下のインジケータの緑の丸の単位で再生する。0.36.0)
  // at: 秒を直接 (一時停止から続けるとき。0.42.0)。その秒までの印の段階はもう出ている
  function begin(sl, from, at) {
    const q = N.queue;                               // onSlideBegin から来た @say は捨てない
    unpause();
    cancel(); N.queue = q; N.docGen = ASL.state.gen || 0;
    const g = N.gen, k = sl ? sl.k : 0;
    if (!N.on || !sl || !ASL.state.started) { flush(); return; }
    const nar = sl.narration, ch = reader();
    if (!nar || !nar.audio) {                        // 声の無いスライド: 読まずに、代理モードなら間を置いて次へ (前は止まったままだった)
      flush();
      if (N.auto && N.on && !N.holdSilent) N.timers.push(setTimeout(() => { if (alive(g, k)) afterNarration(k, g); }, Math.max(0.5, N.gap) * 1000));
      return;
    }
    N.slide = k; N.running = true;
    const dur = isFinite(+nar.dur) ? +nar.dur : 0;
    // 段階 i は marks[i-1] 秒で進める
    const marks = nar.marks || [];
    const list = Array.isArray(marks) ? marks : [marks];
    from = Math.max(0, Math.min(list.length, from | 0));
    let off = from > 0 ? Math.max(0, Math.min(dur, +list[from - 1] || 0)) : 0;
    if (at != null && isFinite(+at)) { off = Math.max(0, Math.min(dur, +at)); from = list.filter((t) => +t <= off).length; }
    ASL.send("narration", { slide: k, phase: "start", dur: nar.dur, from: from, offset: off });
    narrationSubs(nar, g, k, off);
    list.forEach((t, i) => {
      if (i + 1 <= from) return;                     // 始める段階までは、もう出ている
      N.timers.push(setTimeout(() => {
        if (!(N.running && alive(g, k))) return;
        ASL.goto(k, i + 1, false);
        // 語を指すときは「きりっ」「きらきら」(keen)。最後の語では体全体の決めポーズ (重要なポイント)
        const c = reader(); if (!c) return;
        if ((c.pkg.expressions || {}).keen) { const prev = c.expr; c.setExpression("keen"); N.timers.push(setTimeout(() => { if (c.expr === "keen") c.setExpression(prev || "neutral"); }, 1800)); }
        if (i === list.length - 1 && (c.pkg.actions || {}).pose) { c.play("pose"); N.timers.push(setTimeout(() => c.release(), 2200)); }
      }, Math.max(0, t - off) * 1000 / N.rate));          // 声の秒 ÷ 再生の速度 (0.44.0)
    });
    if (ch) {
      // 口を止めるか (nar.still。設定の［吹き込みの声で口を］［代読の声で口を］。0.22.0)。項目の無い前の資料は、吹き込み (synth === false) なら止める
      // 2 人の舞台ではメインがナレーションの声の持ち主なので、口はいつも動かす
      const still = twoStage() ? false : nar.still !== undefined ? !!nar.still : nar.synth === false;
      ch.say({ text: "", mode: "tts", audio: nar.audio, env: nar.env || null, dur: dur, offset: off, still: still, fromNarration: true, onEnd: () => finished(k, g) });
    } else {                                         // キャラクターが無くても声は出す (#voice を直接)
      try {
        const a = document.getElementById("voice"); N.bare = true;
        a.pause(); a.src = ASL.res(nar.audio); a.currentTime = off; applyRate(a);
        if (off > 0) a.onloadedmetadata = () => { if (Math.abs(a.currentTime - off) > 0.2) a.currentTime = off; };   // 読み込む前の currentTime が効かないブラウザに
        a.onended = () => { if (alive(g, k)) finished(k, g); };
        const p = a.play(); if (p && p.catch) p.catch(() => {});
        ASL.send("sayStart", { audio: nar.audio, dur: dur });
      } catch (e) { /* ignore */ }
    }
    // 音が出ない環境でも進む (ended が来ないとき)。asl-char.js の guard (長さ + 0.6 秒) が先に終えるのがふつうで、これは最後の保険
    N.timers.push(setTimeout(() => { if (alive(g, k)) finished(k, g); }, ((dur - off) / N.rate + 3) * 1000));
  }
  // 待たせたセリフを (読み上げが無いときは) すぐ順に言う
  function flush() { N.running = false; if (N.queue.length) drain(() => {}); }

  function finished(k, g) {
    if (!N.running || !alive(g, k)) return;
    N.running = false; N.bare = false; N.subShow = null;
    ASL.send("narration", { slide: k, phase: "end" });
    if (ASL.setSubtitle) ASL.setSubtitle("");
    // 待たせていたセリフ (@say・@cue の say) を順に言ってから、次へ
    drain(() => afterNarration(k, g));
  }
  async function afterNarration(k, g) {
    if (!alive(g, k)) return;
    // プラグイン (クイズなど) が待たせる・行き先を変える (問題を出す → 待つ → 答えを見せる。分岐)
    const r = ASL.plugins ? await ASL.plugins.beforeLeave(ASL.state.tl.slides[k - 1]) : null;
    if (!N.on || !alive(g, k)) return;              // 待っている間に手で動かした・別の資料を開いた → 何もしない (前は新しい読み上げを切っていた)
    if (r && r.stay) return;
    let next = (r && r.slide) ? r.slide : nextWithNarration(k, +1);
    if (!next && N.loop) next = nextWithNarration(0, +1);   // リピート再生: 最後のスライドの後は最初から (0.45.0)
    if (N.auto && next) {
      N.timers.push(setTimeout(() => { if (N.on && alive(g, k)) { if (next === k) document.getElementById("slide").removeAttribute("src"); ASL.goto(next, 0, false); } }, N.gap * 1000));
    } else if (N.auto && !next) {
      ASL.send("narration", { slide: k, phase: "done" });
    }
  }

  // セリフの無いスライドを飛ばす (skip): k から dir の向きで、ナレーションのある次のスライド (無ければ 0)
  function nextWithNarration(k, dir) {
    const sl = ASL.state.tl.slides;
    for (let i = k + dir; i >= 1 && i <= sl.length; i += dir) {
      if (!N.skip || (sl[i - 1].narration && sl[i - 1].narration.audio)) return i;
    }
    return 0;
  }
  // 読み終えるまで先に進めない (lock): asl-input.js と viewer.js が次へ進む前に聞く
  ASL.navLocked = function () {
    if (!(N.on && N.lock && N.running)) return false;
    if (ASL.flashHud) ASL.flashHud(ASL.t("locked"));
    return true;
  };

  // hooks into the viewer / cast
  const prevTimeline = ASL.onTimeline;
  ASL.onTimeline = async function (tl) {
    if (prevTimeline) await prevTimeline(tl);
    const c = tl.config || {};
    N.on = c.narrator === "character" || c.narrator === "takes";     // 代理モードと発表者の吹き込み (0.22.0)
    N.auto = c.narrationAuto !== false && c.narrationAuto !== 0;
    N.gap = (c.narrationGap != null) ? +c.narrationGap : 1.0;
    N.lock = !!c.narrationLock && c.narrationLock !== 0;
    N.skip = !!c.narrationSkipSilent && c.narrationSkipSilent !== 0;
    N.holdSilent = !!c.narrationHoldSilent && c.narrationHoldSilent !== 0;   // 声の無いスライドでは止まる (発表者が自分で話す。0.41.0。N.hold は始める前のセリフを預かる関数なので別の名前)
    cancel(); N.lastK = 0; N.docGen = ASL.state.gen || 0;           // 別の資料を開いたら前の状態を捨てる
    if (ASL.hudNote) ASL.hudNote(N.on ? ASL.t(c.narrator === "takes" ? "narrOnTakes" : "narrOn") : "");
  };
  const prevSlide = ASL.onSlide;
  ASL.onSlide = function (sl) {
    if (prevSlide) prevSlide(sl);
    // セリフの無いスライドに来たら、進んできた向きで次のセリフ付きのスライドへ
    if (N.on && N.skip && !N.holdSilent && !(sl.narration && sl.narration.audio)) {
      const dir = sl.k >= N.lastK ? +1 : -1;
      const next = nextWithNarration(sl.k, dir) || nextWithNarration(sl.k, -dir);
      N.lastK = sl.k;
      if (next && next !== sl.k) { setTimeout(() => ASL.goto(next, 0, false), 0); return; }
    }
    N.lastK = sl.k;
    begin(sl);
  };
  // 台本の字幕 (config.subtitle === "script"): 読み上げの無いとき (発表者・相棒モード)、段階ごとに読んでいる文を出す。
  // 段階 i は i 番目の印を含む文から、次の印を含む文の前まで (段階 0 は最初の印の文まで)。
  // 長ければ上限の文字数で分け、1 枚を「文字数 ÷ 読む速さ (subRate / subRateEn)」秒ずつ出して次へ (最後の 1 枚は次の段階まで)。
  // 2 つの言語を出すときは、遅い方の長さに合わせて、それぞれ文字数の比で替える
  function scriptSubtitle(sl, step) {
    clearSubTimers();
    const c = cfg();
    if (c.subtitle !== "script" || N.running || !ASL.setSubtitle || !sl) return;
    const langs = subLangs() !== "none" ? subLangs() : String(c.audioLang || "ja");
    const lists = [], secs = [];
    for (const lang of ["ja", "en"]) {
      if (!langs.includes(lang) || !sl.text || !sl.text[lang]) continue;
      const m = (sl.textMarks && sl.textMarks[lang]) || [];
      const en = lang === "en";
      const parts = splitSub(sentencesAt(String(sl.text[lang]), Array.isArray(m) ? m : [m], step), en ? c.subMaxCharsEn : c.subMaxChars, lang);
      if (!parts.length) continue;
      const rate = +(en ? c.subRateEn : c.subRate) > 0 ? +(en ? c.subRateEn : c.subRate) : (en ? 15 : 8);
      lists.push(parts); secs.push(parts.join("").length / rate);
    }
    const T = Math.max(0, ...secs);
    const timed = lists.map((parts) => {
      const total = parts.join("").length; let acc = 0;
      return parts.map((p) => { const t = acc / total * T; acc += p.length; return { s: p, t: t }; });
    });
    const sg = N.subGen;
    playSubs(timed, N.subTimers, () => sg === N.subGen);
  }
  function sentencesAt(text, marks, step) {
    // 。！？!? と、後ろが空白か末尾のピリオドで区切る (英語の文も。3.5 のような小数は区切らない)
    const sents = [], re = /(?:[^。！？!?.]|\.(?=[^\s]))*(?:[。！？!?]+|\.+(?=\s|$))|(?:[^。！？!?.]|\.(?=[^\s]))+$/g;
    let m;
    while ((m = re.exec(text)) !== null) sents.push({ end: m.index + m[0].length, s: m[0].trim() });
    if (!sents.length) return "";
    const of = (pos) => { const i = sents.findIndex((x) => pos - 1 < x.end); return i < 0 ? sents.length - 1 : i; };
    const n = marks.length, s = Math.min(step, n);
    const from = s === 0 ? 0 : of(marks[s - 1]);
    const to = s < n ? Math.max(from, of(marks[s]) - 1) : sents.length - 1;
    // 日本語は詰め、英語の文の間は空白 (前は英語の文も詰めて "One.Two." になっていた)
    return sents.slice(from, to + 1).map((x) => x.s).reduce((a, s) => a + (/[A-Za-z0-9.,;:!?)"']$/.test(a) && /^[A-Za-z0-9("']/.test(s) ? " " : "") + s, "");
  }
  const prevStep = ASL.onStep;
  ASL.onStep = function (sl, step) {
    if (prevStep) prevStep(sl, step);
    scriptSubtitle(sl, step);
  };

  ASL.onStarted = function () {
    const tl = ASL.state.tl; if (!tl) return;
    // 始める前に取っておいたセリフを待ち行列へ。begin は待ち行列を残すので、読み上げがあれば読み終えてから、無ければすぐに言う
    N.queue = N.queue.concat(N.prestart); N.prestart = [];
    const sl = tl.slides[ASL.state.slide - 1];
    begin(sl);
    scriptSubtitle(sl, ASL.state.step);             // begin が字幕を消すので、読まないなら台本の字幕を出し直す (前は 1 枚目の段階 0 が出なかった)
  };
  ASL.onUserNav = function (k, step, changedSlide) {
    // 手動で送ったら、このスライドの読み上げはやめる (次のスライドではまた読む)。読み終えた後の「次へ」の待ちも捨てる
    // (読み終えてから手で段階を進めている最中に、勝手に次のスライドへ行かないように)
    // 同じスライドで段階を動かしたら、その段階の印の時刻から読み直す (印の数までの段階。0.36.0)。
    // 印より後の段階 (クイズ・まとめ) へ動かしたときと、読み上げが無い・切ってあるときは、今までどおりやめるだけ
    unpause();                                       // 止めている間に手で段階を動かしたら、一時停止はやめる
    if (changedSlide) return;
    const tl = ASL.state.tl, sl = tl ? tl.slides[k - 1] : null;
    const marks = sl && sl.narration ? [].concat(sl.narration.marks || []) : [];
    if (willNarrate(sl) && step <= marks.length) { begin(sl, step); return; }
    if (N.running) cancel(); else { clearTimers(); N.gen++; }
  };
  // 一時停止 (K・右上の ⏸。0.42.0): 声の位置を覚えて、読み上げ・段階の時計・
  // 字幕・次のスライドへの送りをすべて止める。もう一度押すと、止めた秒から読み直す。読み終えた後 (クイズの待ち・次へ進む前の間) に
  // 止めたときは、続けると次へ進むところから。止めている間に手でスライド・段階を動かしたら、一時停止はやめてそこから普通に読む
  N.paused = null;
  function showPause(on) {
    try {
      const m = document.getElementById("pauseMark"); if (m) m.classList.toggle("hidden", !on);
      const b = document.getElementById("toolPause"); if (b) b.textContent = on ? "▶" : "⏸";
    } catch (e) { /* ignore */ }
  }
  function unpause() { if (N.paused) { N.paused = null; showPause(false); } }
  ASL.togglePause = function () {
    const tl = ASL.state.tl, k = ASL.state.slide, sl = tl ? tl.slides[k - 1] : null;
    if (N.paused) {
      const p = N.paused; unpause();
      if (!sl || p.k !== k || !N.on || (ASL.state.gen || 0) !== p.doc) return;
      if (p.t != null) begin(sl, 0, p.t); else afterNarration(k, N.gen);
      return;
    }
    if (!N.on || !ASL.state.started || !sl) return;  // 読み上げていないとき (発表者モード・N で切ったとき) は何もしない
    let t = null;
    if (N.running && sl.narration && sl.narration.audio) {
      try { const a = document.getElementById("voice"); if (a && isFinite(a.currentTime)) t = a.currentTime; } catch (e) { /* ignore */ }
    }
    cancel();
    N.paused = { k: k, t: t, doc: ASL.state.gen || 0 };
    showPause(true);
    ASL.send("narration", { slide: k, phase: "pause", at: t });
  };
  N.isPaused = () => !!N.paused;
  // 再生の速度 (< > キー・右上の「×1」。0.44.0。段階は VoicedSlide の HTML と同じ):
  // 声は audio.playbackRate (高さは変えない)、段階の印・字幕・保険の待ちは「声の秒 ÷ 速度」で進める。読んでいる途中で替えたら、
  // 一時停止と同じく今の声の位置から読み直す (begin の at)。止めているときは、続けるときに新しい速さで
  N.RATES = [0.75, 1, 1.25, 1.5, 2];
  function applyRate(a) {
    if (ASL.applyRate) { ASL.applyRate(a); return; }
    try { a.defaultPlaybackRate = N.rate; a.playbackRate = N.rate; } catch (e) { /* ignore */ }
  }
  ASL.setRate = function (r) {
    r = +r; if (!(r > 0) || r === N.rate) { if (ASL.showRate) ASL.showRate(N.rate); return; }
    N.rate = r;
    let a = null, t = null;
    try { a = document.getElementById("voice"); if (a) { if (isFinite(a.currentTime)) t = a.currentTime; applyRate(a); } } catch (e) { /* ignore */ }
    if (ASL.showRate) ASL.showRate(r);
    ASL.send("rate", { rate: r });
    if (N.paused) return;
    const tl = ASL.state.tl, sl = tl ? tl.slides[ASL.state.slide - 1] : null;
    if (N.running && sl && sl.narration && sl.narration.audio && t != null) begin(sl, 0, t);
  };
  // リピート再生 (R キー・右上の 🔁。0.45.0): 最後のスライドを読み終えたら、
  // 止めずに最初のスライドから続ける (展示・会場で流し続ける用)。既定はオフ。読み上げで自動で進むときだけ効く
  N.loop = false;
  ASL.toggleLoop = function (v) {
    N.loop = (v == null) ? !N.loop : !!v;
    if (ASL.showLoop) ASL.showLoop(N.loop);
    ASL.send("loop", { on: N.loop });
  };
  ASL.isLoop = () => !!N.loop;
  // d = +1 / -1: 一つ速く・遅く (端で止まる)。d = 0: 順に回す (右上のボタン。2 の次は 0.75)
  ASL.stepRate = function (d) {
    const R = N.RATES; let i = R.indexOf(N.rate); if (i < 0) i = R.indexOf(1);
    ASL.setRate(d ? R[Math.max(0, Math.min(R.length - 1, i + d))] : R[(i + 1) % R.length]);
  };
  ASL.toggleNarration = function () {
    unpause();
    N.on = !N.on;
    if (ASL.hudNote) ASL.hudNote(N.on ? ASL.t("narrOn") : "");
    const tl = ASL.state.tl, sl = tl ? tl.slides[ASL.state.slide - 1] : null;
    if (N.on) { if (sl) begin(sl); } else cancel();
    scriptSubtitle(sl, ASL.state.step);             // 読み上げを止めたら台本の字幕に (読んでいる間は何もしない)
  };
})();
