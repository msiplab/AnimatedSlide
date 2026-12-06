/* Quiz plugin (plugins/quiz): @quiz shows a multiple-choice panel at step `from` (timeline slides[k].fx.quiz,
   aslQuizPlugin). Answer by clicking a choice or pressing its number key. While a quiz is shown and not answered,
   "next" is blocked (config.quizLock). @branch on=<quiz> correct= wrong= c<N>= and @goto <target> when=<quiz>.<cond>
   change where "next" goes when leaving the slide. In proxy mode (the character reads, also recording) the quiz is
   shown after the narration, the answer is revealed after config.quizAutoSec, then the talk goes on.
   Learning (0.19.0): a quiz that must be passed (config.quizPass or pass=yes) keeps "next" blocked until the right
   answer; a wrong answer offers a retry, or the explanation slides (explain=slide:N[-M]) and then the retry. Those
   slides are skipped in the normal order. With passing on (or @course with config.courseInOrder), a jump past the
   slides reached so far is refused (onGate).
   A quiz with group=<name> is part of a test: no retry, no right / wrong shown (feedback=yes to show it).
   config.quizShuffle (or shuffle=yes) shows the choices in an order of its own per student (seed from plugins/course).
   ASL.quiz is a read-only view; restoring answers and the seed go only to the first caller of ASL.quiz.claim() (course).
   Answers go to MATLAB as plugin {id: "quiz", name: "answer", data: {quiz, choice, correct, sec, auto, attempt}}
   and to ASL.quiz.on(fn) listeners (plugins/course keeps the record).                                              */
(function () {
  "use strict";
  const ASL = window.ASL;
  const $ = (id) => document.getElementById(id);
  const TXT = {
    ja: { right: "⭕ 正解！", wrong: "❌ 残念…", answer: "正解は ", poll: "ありがとうございます", lock: "🔒 クイズに答えてから進みます",
          again: "❌ 残念… もう一度考えてみましょう", retry: "↻ もう一度", explain: "📖 解説を見る", passLock: "🔒 正解してから進みます",
          recorded: "回答しました", gate: "🔒 課題を解いてから進みます", back: "解説を読んだら、もう一度クイズに挑戦します" },
    en: { right: "⭕ Correct!", wrong: "❌ Not quite…", answer: "The answer is ", poll: "Thank you", lock: "🔒 Answer the quiz to go on",
          again: "❌ Not quite… think again", retry: "↻ Try again", explain: "📖 See the explanation", passLock: "🔒 Answer correctly to go on",
          recorded: "Answer recorded", gate: "🔒 Solve the tasks to go on", back: "After the explanation, you will try the quiz again" }
  };
  const t = (k) => { const L = TXT[(ASL.state && ASL.state.lang) || document.documentElement.lang] || TXT.ja; return L[k] || TXT.ja[k]; };
  // res: id → {choice, correct} (今の答え)、att: id → 答えた回数、passed: id → 正解した、trip: 解説を見ている間 {quiz, slide, from, list}
  const Q = { conf: {}, res: {}, att: {}, passed: {}, items: [], sl: null, cur: null, shownAt: 0, ctx: null,
              trip: null, frontier: 1, allow: 0, explainSlides: new Set(), byId: {}, listeners: [], gating: false,
              seed: Math.random().toString(36).slice(2), order: {} };

  function host() {
    let h = $("quiz");
    if (!h) { h = document.createElement("div"); h.id = "quiz"; $("stage").insertBefore(h, $("subtitle")); }   // 字幕・暗転・案内・キーの一覧より下
    return h;
  }
  const quizzes = () => Q.items.filter((i) => i.kind === "quiz");
  const yes = (v) => v === true || v === 1 || /^(yes|true|on|1)$/i.test(String(v == null ? "" : v));
  const no = (v) => v === false || v === 0 || /^(no|false|off|0)$/i.test(String(v == null ? "" : v));
  const isTest = (qz) => !!(qz.group && String(qz.group).length);
  // 正解するまで進めない: answer>0 で、テストではなく、pass=yes か (pass=no でなく) 設定の quizPass
  const mustPass = (qz) => qz.answer > 0 && !isTest(qz) && (qz.pass != null && qz.pass !== "" ? yes(qz.pass) : yes(Q.conf.quizPass));
  const showsResult = (qz) => !isTest(qz) || yes(qz.feedback);
  // 選択肢の並び: 学生ごと (seed) に決まった順。order[i] = i 番目に見せる元の番号 - 1
  function orderOf(qz) {
    const n = (qz.choices || []).length, ord = [...Array(n).keys()];
    const on = qz.shuffle != null && qz.shuffle !== "" ? yes(qz.shuffle) : yes(Q.conf.quizShuffle);
    if (on && n > 1) {
      let h = 0x811c9dc5;
      for (const c of String(Q.seed) + "|" + qz.id) { h ^= c.charCodeAt(0); h = Math.imul(h, 16777619) >>> 0; }
      const rnd = () => { h ^= h << 13; h >>>= 0; h ^= h >>> 17; h ^= h << 5; h >>>= 0; return h / 4294967296; };
      for (let i = n - 1; i > 0; i--) { const j = Math.floor(rnd() * (i + 1)); [ord[i], ord[j]] = [ord[j], ord[i]]; }
    }
    return (Q.order[qz.id] = ord);
  }
  const shownNo = (qz, n) => (Q.order[qz.id] || orderOf(qz)).indexOf(n - 1) + 1;   // 元の番号 → 見せている番号
  // right= / wrong= の説明をパネルにも出すか (設定 quizNote。既定はオン)。オフでも、キャラクターが反応しない (quizReact オフ・
  // キャラクターがいない) ときは吹き出しが出ないので、パネルに出す
  const reacts = () => !(Q.conf.quizReact === false || Q.conf.quizReact === 0) && !!ASL.onAct && !!ASL.onSay;
  const showNote = () => !(Q.conf.quizNote === false || Q.conf.quizNote === 0) || !reacts();
  function emit(ev) { for (const f of Q.listeners) { try { f(ev); } catch (e) { /* 記録の側の誤りで止めない */ } } }

  function close() { host().innerHTML = ""; Q.cur = null; }
  function show(qz, force) {
    if (Q.cur === qz && !force) return;
    close(); Q.cur = qz; Q.shownAt = performance.now();
    const p = document.createElement("div"); p.className = "quiz-panel";
    p.addEventListener("mousedown", (e) => e.stopPropagation());   // パネルのクリックでスライドを送らない
    p.addEventListener("wheel", (e) => e.stopPropagation());
    const at = String(qz.at || "0.08,0.12,0.64").split(/[\s,]+/).map(Number);   // x,y,w (スライドの割合。既定は左上寄り)
    const [x0, y0] = ASL.toStage(at[0], at[1]), [x1] = ASL.toStage(at[0] + (at[2] || 0.64), at[1]);
    Object.assign(p.style, { left: x0 + "px", top: y0 + "px", width: (x1 - x0) + "px" });
    const qd = document.createElement("div"); qd.className = "quiz-q"; qd.textContent = qz.q || ""; p.appendChild(qd);
    const cs = document.createElement("div"); cs.className = "quiz-choices"; p.appendChild(cs);
    orderOf(qz).forEach((i, pos) => {                       // dataset.n は元の番号 (答え・記録・正解の判定はこちら)
      const b = document.createElement("button"); b.className = "quiz-choice"; b.dataset.n = i + 1;
      b.innerHTML = '<span class="num">' + (pos + 1) + "</span><span></span>"; b.lastChild.textContent = qz.choices[i];
      b.addEventListener("click", (e) => { e.stopPropagation(); answer(i + 1, false); });
      cs.appendChild(b);
    });
    const m = document.createElement("div"); m.className = "quiz-msg"; p.appendChild(m);
    const nt = document.createElement("div"); nt.className = "quiz-note"; p.appendChild(nt);   // right= / wrong= の説明 (吹き出しはパネルの裏に隠れるので、パネルにも出す。設定 quizNote でオフ)
    const acts = document.createElement("div"); acts.className = "quiz-acts"; p.appendChild(acts);
    host().appendChild(p);
    fitPanel(p);
    requestAnimationFrame(() => p.classList.add("on"));
    if (Q.res[qz.id]) mark(qz, Q.res[qz.id].choice, true);   // 戻ってきたら答えを見せたまま
  }
  function button(label, fn) {
    const b = document.createElement("button"); b.className = "quiz-act"; b.textContent = label;
    b.addEventListener("click", (e) => { e.stopPropagation(); fn(); });
    return b;
  }
  function mark(qz, n, quiet) {
    const p = host().querySelector(".quiz-panel"); if (!p) return;
    const r = Q.res[qz.id];
    const msg = p.querySelector(".quiz-msg"), acts = p.querySelector(".quiz-acts"), note = p.querySelector(".quiz-note");
    acts.innerHTML = ""; if (note) note.textContent = "";
    const pending = mustPass(qz) && r && r.correct === false;     // 間違えた: 正解は見せず、もう一度 (か解説)
    p.querySelectorAll(".quiz-choice").forEach((b) => {
      b.disabled = true;
      const k = +b.dataset.n;
      if (pending || !showsResult(qz)) { if (k === n) b.classList.add(pending ? "wrong" : "picked"); }
      else if (qz.answer > 0 && k === qz.answer) b.classList.add("right");
      else if (k === n) b.classList.add(qz.answer > 0 ? "wrong" : "picked");
    });
    if (!showsResult(qz)) { msg.textContent = t("recorded"); msg.className = "quiz-msg"; return; }
    if (qz.answer === 0) { msg.textContent = t("poll"); return; }
    if (n === 0) { msg.textContent = t("answer") + shownNo(qz, qz.answer) + ". " + qz.choices[qz.answer - 1]; return; }
    if (pending) {
      msg.textContent = t("again"); msg.className = "quiz-msg wrong";
      if (explainList(qz).length) acts.appendChild(button(t("explain"), () => startExplain(qz)));
      else acts.appendChild(button(t("retry"), () => retry(qz)));
      if (note && qz.wrong && showNote()) note.textContent = String(qz.wrong);
      fitPanel(p);
      if (!quiet) { react(qz, false); ding(false); }
      return;
    }
    msg.textContent = r.correct ? t("right") : t("wrong") + "　" + t("answer") + shownNo(qz, qz.answer) + ". " + qz.choices[qz.answer - 1];
    msg.className = "quiz-msg " + (r.correct ? "right" : "wrong");
    { const line = r.correct ? qz.right : qz.wrong; if (note && line && showNote()) note.textContent = String(line); }
    fitPanel(p);
    if (!quiet) { react(qz, r.correct); ding(r.correct); }
  }
  // 説明やボタンが増えてパネルが舞台の下にはみ出すときは、上へずらす (舞台は 1080 px)
  function fitPanel(p) {
    try {
      const H = 1080, h = p.offsetHeight || 0, top = parseFloat(p.style.top) || 0;
      if (h && top + h > H - 20) p.style.top = Math.max(10, H - 20 - h) + "px";
    } catch (e) { /* 大きさを測れない環境 (テスト) ではそのまま */ }
  }
  // 正解・不正解の効果音 (設定 quizSound)。Web Audio でその場で作る (音のファイルを持たない)。答えのクリックの中で鳴らすので自動再生の制限にかからない
  function ding(ok) {
    if (Q.conf.quizSound === false || Q.conf.quizSound === 0) return;
    const AC = typeof window !== "undefined" && (window.AudioContext || window.webkitAudioContext); if (!AC) return;
    try {
      const ac = Q.ac || (Q.ac = new AC()); if (ac.state === "suspended") ac.resume();
      const t0 = ac.currentTime + 0.02;
      const notes = ok ? [[1046.5, 0, 0.25], [1568, 0.13, 0.6]]      // ピンポーン (C6 → G6)
                       : [[150, 0, 0.18], [150, 0.24, 0.32]];        // ブッブー (低い矩形波を 2 回)
      for (const [f, at, len] of notes) {
        const o = ac.createOscillator(), g = ac.createGain();
        o.type = ok ? "sine" : "square"; o.frequency.value = f;
        g.gain.setValueAtTime(0.0001, t0 + at);
        g.gain.linearRampToValueAtTime(ok ? 0.3 : 0.12, t0 + at + 0.01);
        g.gain.exponentialRampToValueAtTime(0.0001, t0 + at + len);
        o.connect(g); g.connect(ac.destination); o.start(t0 + at); o.stop(t0 + at + len + 0.05);
      }
    } catch (e) { /* 音を出せない環境では鳴らさない */ }
  }
  function react(qz, ok) {
    if (Q.conf.quizReact === false || Q.conf.quizReact === 0 || !ASL.onAct) return;
    const pkg = ASL.cast && ASL.cast.active && ASL.cast.chars[ASL.cast.active] ? ASL.cast.chars[ASL.cast.active].pkg : null;
    const has = (e) => pkg && pkg.expressions && pkg.expressions[e];
    ASL.onAct({ actions: ok ? [{ type: "setExpression", expr: has("happy") ? "happy" : "neutral" }, { type: "gesture", name: "cheer" }]
                            : [{ type: "setExpression", expr: has("oops") ? "oops" : (has("surprised") ? "surprised" : "neutral") }, { type: "gesture", name: "nod" }] });
    const line = ok ? qz.right : qz.wrong;
    if (line && ASL.onSay) ASL.onSay({ text: String(line), mode: "bubble" });
  }
  function answer(n, auto) {
    const qz = Q.cur; if (!qz || Q.res[qz.id]) return;
    const correct = qz.answer > 0 ? n === qz.answer : null;
    Q.res[qz.id] = { choice: n, correct: correct };
    if (!auto) Q.att[qz.id] = (Q.att[qz.id] || 0) + 1;
    if (correct === true || (!mustPass(qz) && n > 0)) Q.passed[qz.id] = true;
    const ev = { quiz: qz.id, slide: Q.sl ? Q.sl.k : 0, choice: n, correct: correct, auto: !!auto, attempt: Q.att[qz.id] || 0,
                 sec: +((performance.now() - Q.shownAt) / 1000).toFixed(1) };
    Q.ctx.send("answer", ev);
    emit(Object.assign({ type: "answer", group: isTest(qz) ? String(qz.group) : "", at: new Date().toISOString() }, ev));
    mark(qz, n, auto);
  }
  function retry(qz) {
    delete Q.res[qz.id];
    emit({ type: "retry", quiz: qz.id });
    if (Q.sl) show(qz, true);
  }
  // 解説のスライド: explain=slide:7 / slide:7-9 / 7,9
  function explainList(qz) {
    const s = String(qz.explain || "").replace(/slide:/g, ""); if (!s) return [];
    const out = [];
    for (const part of s.split(/[\s,]+/)) {
      const m = /^(\d+)(?:-(\d+))?$/.exec(part); if (!m) continue;
      for (let k = +m[1]; k <= +(m[2] || m[1]); k++) out.push(k);
    }
    const n = ASL.state.tl ? ASL.state.tl.slides.length : 0;
    return out.filter((k) => k >= 1 && k <= n);
  }
  function startExplain(qz) {
    const list = explainList(qz); if (!list.length || !Q.sl) return;
    Q.trip = { quiz: qz.id, slide: Q.sl.k, from: qz.from, list };
    emit({ type: "explain", quiz: qz.id });
    note(t("back"));
    ASL.goto(list[0], 0);
  }
  function endTrip() {           // 解説から出る: クイズをもう一度
    const tr = Q.trip; Q.trip = null;
    if (tr) { delete Q.res[tr.quiz]; emit({ type: "retry", quiz: tr.quiz }); }
    return tr;
  }
  function stepTo(step) {
    const due = quizzes().filter((q) => step >= q.from).pop();
    if (due) show(due); else close();
  }
  // 行き先: @branch / @goto (このスライドから出るとき)
  function cond(spec) {           // "q1.correct" / "q1.wrong" / "q1.c2" / "q1.none"
    const m = /^([^.]+)\.(correct|wrong|none|c(\d))$/.exec(String(spec || "")); if (!m) return true;
    const r = Q.res[m[1]];
    if (m[2] === "none") return !r || !r.choice;
    if (!r || !r.choice) return false;
    if (m[3]) return r.choice === +m[3];
    return m[2] === "correct" ? r.correct === true : r.correct === false;
  }
  function where() {
    for (const b of Q.items) {
      let to = null;
      if (b.kind === "branch") {
        const r = Q.res[b.on];
        if (!r || !r.choice) to = b.none || null;
        else to = b["c" + r.choice] || (r.correct === true ? b.correct : (r.correct === false ? b.wrong : null)) || null;
      } else if (b.kind === "goto" && cond(b.when)) to = b.to;
      if (!to || to === "next") continue;
      if (to === "stay") return { stay: true };
      if (to === "end") return { slide: ASL.state.tl.slides.length, step: 0 };
      const m = /^slide:(\d+)$/.exec(to); if (m) return { slide: +m[1], step: 0 };
    }
    return null;
  }
  // このスライドから出るときの行き先 (解説の途中なら次の解説かクイズへ戻る。ふつうの順では解説のスライドを飛ばす)
  function leaveTo(sl) {
    if (Q.trip && Q.trip.list.includes(sl.k)) {
      const i = Q.trip.list.indexOf(sl.k);
      if (i < Q.trip.list.length - 1) return { slide: Q.trip.list[i + 1], step: 0 };
      const tr = endTrip();
      return { slide: tr.slide, step: tr.from };
    }
    const r = where(); if (r) return r;
    if (!Q.explainSlides.size) return null;
    const n = ASL.state.tl.slides.length;
    let k = sl.k + 1;
    while (k <= n && Q.explainSlides.has(k)) k++;
    if (k === sl.k + 1) return null;
    return k <= n ? { slide: k, step: 0 } : { stay: true };
  }
  const lockOn = (qz) => mustPass(qz) || (Q.conf.quizLock !== false && Q.conf.quizLock !== 0);
  function locked() {
    const qz = Q.cur; if (!qz || !lockOn(qz)) return false;
    const r = Q.res[qz.id];
    return !r || (mustPass(qz) && r.correct !== true);
  }
  function note(s) { if (ASL.flashHud) ASL.flashHud(s); }
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  function remember(r, sl) {          // 次へ進む行き先は通してよい (onGate)
    Q.allow = r && r.slide ? r.slide : (r && r.stay ? 0 : sl.k + 1);
    return r;
  }

  // 学習の記録から戻す (plugins/course): {res, att, passed, frontier}
  const restore = (s) => {
    s = s || {};
    Q.res = Object.assign({}, s.res || {}); Q.att = Object.assign({}, s.att || {}); Q.passed = Object.assign({}, s.passed || {});
    for (const id of Object.keys(Q.res)) {      // 間違えたままのものは、開き直したら答える前に戻す
      const qz = Q.byId[id];
      if (qz && mustPass(qz) && Q.res[id].correct !== true) delete Q.res[id];
    }
    Q.frontier = Math.max(1, s.frontier | 0 || 1);
    if (Q.sl) { close(); stepTo(ASL.state.step || 0); }
  };
  const copy = (o) => JSON.parse(JSON.stringify(o));
  let claimed = false;
  // ASL.quiz: 見るだけ (書き換えられる物は渡さない。コンソールから答えを足せないように)
  ASL.quiz = Object.freeze({
    on: (fn) => { Q.listeners.push(fn); },
    all: () => copy(Object.values(Q.byId)),
    snapshot: () => copy({ res: Q.res, att: Q.att, passed: Q.passed, frontier: Q.frontier }),
    get res() { return copy(Q.res); },
    get att() { return copy(Q.att); },
    get passed() { return copy(Q.passed); },
    get explainSlides() { return new Set(Q.explainSlides); },
    get locked() { return !!locked(); },                 // クイズが出ていて、まだ進めない
    // 記録から戻す・選択肢の並びの種を決める窓口は、最初に頼んだ 1 つ (plugins/course が読み込み時に) だけに渡す
    claim: () => {
      if (claimed) return null;
      claimed = true;
      return { restore, setSeed: (s) => { Q.seed = String(s || Q.seed); Q.order = {}; } };
    }
  });

  ASL.plugins.register("quiz", (ctx) => {
    Q.ctx = ctx;
    return {
      onTimeline: (tl) => {
        Q.conf = tl.config || {}; Q.res = {}; Q.att = {}; Q.passed = {}; Q.trip = null; Q.frontier = 1; Q.allow = 0; Q.order = {};
        Q.byId = {}; Q.explainSlides = new Set();
        for (const sl of tl.slides || []) {
          for (const it of ASL.plugins.items(sl, "quiz")) {
            if (it.kind !== "quiz") continue;
            Q.byId[it.id] = Object.assign({ slide: sl.k }, it);
            explainList(it).forEach((k) => Q.explainSlides.add(k));
          }
        }
        // 先へ飛ばない: 正解するまで進めないクイズがあるとき、または @course があって順に見る設定 (courseInOrder) のとき
        const hasCourse = (tl.slides || []).some((sl) => ASL.plugins.items(sl, "course").some((i) => i.kind === "course"));
        Q.gating = Object.values(Q.byId).some(mustPass) || (hasCourse && !no(Q.conf.courseInOrder));
        host();
      },
      onSlide: (sl, items) => { Q.sl = sl; Q.items = items || []; close(); stepTo(ASL.state.step || 0); },
      onStep: (sl, step) => stepTo(step),
      onBeforeNext: ({ sl, leaving }) => {
        if (locked()) {
          const qz = Q.cur, r = Q.res[qz.id];
          if (r && r.correct === false && mustPass(qz)) {          // 間違えたあと「次へ」: 解説か、もう一度
            if (explainList(qz).length) startExplain(qz); else retry(qz);
            return "block";
          }
          note(t(mustPass(qz) ? "passLock" : "lock")); return "block";
        }
        return leaving ? remember(leaveTo(sl), sl) : null;
      },
      // 課題を解かずに先へ飛ばない (正解するまで進めないクイズがあるとき)。行ったことのあるスライド・解説・次へ進む行き先は通す
      onGate: (from, to) => {
        if (!Q.gating) return null;
        if (Q.trip && !Q.trip.list.includes(to) && Q.trip.list.includes(from)) {   // 解説の途中で外へ: クイズに戻ってもう一度
          const tr = endTrip();
          if (to > Q.frontier) return tr.slide;
          return null;
        }
        if (to <= Q.frontier || (Q.trip && Q.trip.list.includes(to)) || to === Q.allow) {
          Q.allow = 0;
          if (to > Q.frontier && !Q.explainSlides.has(to)) { Q.frontier = to; emit({ type: "frontier", frontier: to }); }
          return null;
        }
        note(t("gate"));
        return from <= Q.frontier ? from : Q.frontier;
      },
      // スライドの一覧 (0.46.0) から飛べる上限: 答えを待っているクイズが出ている間は今のスライドまで、正解するまで進めないクイズが
      // ある資料 (gating) では行ったことのある所 (frontier) まで。onGate と同じ決まりを、一覧が先に見せるため
      onReach: () => {
        const cur = Q.sl ? Q.sl.k : (ASL.state.slide || 1);
        if (Q.gating) return locked() ? Math.min(cur, Q.frontier) : Q.frontier;
        return locked() ? cur : null;
      },
      // 代理モード: 読み終えたらクイズを出し、quizAutoSec 秒で答えを見せ (誰も答えなければ)、少し見せてから進む。
      // 正解するまで進めないクイズは、正解するまで待つ (自動で答えない)。quizAutoWait なら、答える (正誤を問わない) まで待つ
      // (0.37.0。クイズを勝手に進めず、答えるまで止める。録画の間は答える人がいないので待たない)
      onBeforeLeave: async (sl) => {
        const qs = quizzes(); if (!qs.length) return remember(leaveTo(sl), sl);
        const gen = ASL.state.gen || 0, items0 = Q.items;
        const gone = () => ASL.state.slide !== sl.k || (ASL.state.gen || 0) !== gen || Q.items !== items0;   // 別の枚・別の資料に移った
        for (const qz of qs) {
          if (gone()) return null;
          if (ASL.state.step < qz.from) ASL.goto(sl.k, qz.from, false);
          show(qz);
          const demo = Q.conf.quizDemoAnswer === true || Q.conf.quizDemoAnswer === 1 || String(Q.conf.quizDemoAnswer) === "true";
          if (demo && qz.answer > 0) {                   // デモ (quizDemoAnswer): 少し考えてから、正しい選択肢を選ぶ (クリックと同じ扱い)
            await sleep(Math.min(3, +(Q.conf.quizAutoSec || 6) / 2) * 1000);
            if (gone()) return null;
            if (!Q.res[qz.id]) answer(qz.answer, false);
            await sleep(2500);
            continue;
          }
          if (mustPass(qz)) {
            while (!(Q.res[qz.id] && Q.res[qz.id].correct === true)) { if (gone()) return null; await sleep(200); }
            await sleep(1500);
            continue;
          }
          const sec = +(Q.conf.quizAutoSec || 6);
          const wait = yes(Q.conf.quizAutoWait === undefined ? false : Q.conf.quizAutoWait) && !ASL.state.recording;
          const t0 = performance.now();
          while (!Q.res[qz.id] && (wait || performance.now() - t0 < sec * 1000)) {
            if (gone()) return null;
            await sleep(200);
          }
          if (gone()) return null;
          if (!Q.res[qz.id] && !isTest(qz)) answer(0, true);
          while (isTest(qz) && !Q.res[qz.id]) { if (gone()) return null; await sleep(200); }   // テストは答えるまで待つ
          await sleep(2500);
        }
        return gone() ? null : remember(leaveTo(sl), sl);
      },
      onKey: (e) => {
        if (!Q.cur || Q.res[Q.cur.id]) return false;
        const n = +e.key;
        if (n >= 1 && n <= (Q.cur.choices || []).length) { answer((Q.order[Q.cur.id] || orderOf(Q.cur))[n - 1] + 1, false); return true; }
        return false;
      },
      probe: () => ({ shown: Q.cur ? Q.cur.id : "", answered: Object.keys(Q.res).length, results: Q.res, locked: !!locked(),
                      attempts: Q.att, passed: Q.passed, frontier: Q.frontier, trip: Q.trip ? Q.trip.quiz : "" })
    };
  });
})();
