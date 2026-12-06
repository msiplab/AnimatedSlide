/* Course plugin (plugins/course): learning record and certificate code.
   @course (timeline slides[k].fx.course) turns it on: the viewer asks for the student ID (config.courseAskId), keeps the
   quiz answers (ASL.quiz.on) per student ID on this PC only (localStorage in a browser; in MATLAB's presenter window the
   files of asl.learningDir via plugin messages "load" / "save"), and resumes where the student stopped.
   @summary shows the summary at step `from`: tasks (tries, first try, result), the test score (quizzes with group=<test>),
   the certificate code (ASLCert.seal with the teacher's public key config.certKey; the fields are chosen by config.cert*),
   [Copy], [Open the submission page] (@course submit= / config.courseSubmitUrl: the school system's quiz) and [Save the PDF]. */
(function () {
  "use strict";
  const ASL = window.ASL, Cert = window.ASLCert;
  const QA = ASL.quiz && ASL.quiz.claim ? ASL.quiz.claim() : null;     // 答えを戻す・選択肢の並びの種 (quiz から 1 度だけもらう)
  const $ = (id) => document.getElementById(id);
  const TXT = {
    ja: { login: "在籍番号を入れてください", sid: "在籍番号", name: "氏名", start: "始める", badId: "在籍番号の形が違います",
          sidAgain: "在籍番号 (確認のため、もう一度)", idMismatch: "1 回目と 2 回目の在籍番号が違います",
          needLogin: "🔒 在籍番号を入れてから始めます", resume: "前回の続き (スライド {n}) から", summary: "学習のまとめ",
          task: "課題", tries: "回数", first: "1 回目", result: "結果", ok: "○ 正解", ng: "× まだ", none: "– 未回答", polled: "○ 回答",
          test: "まとめテスト", score: "{c} / {t} 問 正解 ({p} 点)", pass: "合格", fail: "不合格 (合格は {p} 点以上)", unanswered: "まだ答えていない問題が {n} 問あります",
          code: "修了証のコード", copy: "📋 コピー", copied: "コピーしました", forms: "📝 提出先を開く", pdf: "📄 控えの PDF を保存",
          noKey: "講師の鍵が資料に入っていないので、修了証のコードは作れません", inCode: "コードに入っている情報", certNo: "修了証の番号",
          howto: "コードをコピーして、{where}に貼り付けてください。中身は講師だけが読めます",
          course: "科目", time: "日時", tasks: "課題", duration: "学習の時間", minutes: "{n} 分", making: "コードを作っています…",
          certTitle: "修 了 証", certSub: "Certificate of Completion", certBody: "上記の者は、本教材の学習を修了したことを証明します。",
          certNote: "この控えの内容は、上のコードと QR コードに暗号化されています。講師が秘密鍵で開いて確かめます。控えの書き換えは無効です。",
          saved: "PDF を保存しました", user: "在籍番号: {id}", change: "在籍番号を変える",
          seen: "見たスライド", unseen: "まだ見ていないスライドがあります: {list}", notDone: "まだ正解していない課題があります: {list}",
          notYet: "資料を最後まで通すと、修了証のコードが出ます", reset: "この在籍番号の記録を消して最初から", resetConfirm: "もう一度押すと {id} の記録を消します (元に戻せません)", resetDone: "{id} の記録を消しました。番号を確かめて［始める］を押してください", broken: "記録が書き換えられていたので、最初から始めます",
          testThere: "まとめテストは{where}で受けてください", testThereHow: "1. ［📋 コピー］で修了証のコードをコピー\n2. ［📝 提出先を開く］\n3. 小テストに答え、コードの欄に貼り付けて、1 回で提出",
          testThereHowNoUrl: "1. ［📋 コピー］で修了証のコードをコピー\n2. 提出先の小テストに答え、コードの欄に貼り付けて、1 回で提出",
          practice: "この点数は練習です (成績は{where}で)",
          where: "学務情報システムの小テスト",
          pdfThere: "修了証は、控えの PDF を{where}に添付して提出してください", pdfHow: "1. ［📄 控えの PDF を保存］で修了証の PDF を保存\n2. 保存した PDF を、{where}に添付して送る",
          pdfHowto: "［📄 控えの PDF を保存］で保存し、{where}に添付して提出してください。コードと QR コードの中身は講師だけが読めます", whereMail: "講師宛てのメール",
          pdfConfirm: "修了証の PDF を提出しましたか？ まだなら［📄 控えの PDF を保存］で保存して、メールに添付して送ってから終了してください。",
          finish: "✅ 終了する", endTitle: "お疲れさまでした", endTab: "このタブ (ウィンドウ) は閉じてかまいません。",
          endBack: "← 資料に戻る", confirm: "修了証のコードを提出しましたか？ まだなら［📋 コピー］して提出先に貼り付けてから終了してください。",
          confirmYes: "提出した (終了する)", confirmNo: "戻る", theEnd: "これで終わりです (まとめの［✅ 終了する］で閉じます)", close: "✅ 閉じる", closeHint: "これで終わりです (右上の［✅ 閉じる］で閉じます)", theEndPlain: "これで終わりです", wait: "⏳ あと {n} 秒で次へ進めます", loginHere: "在籍番号を入れると、修了証のコードが出ます" },
    en: { login: "Enter your student ID", sid: "Student ID", name: "Name", start: "Start", badId: "The student ID does not look right",
          sidAgain: "Student ID (again, to confirm)", idMismatch: "The two student IDs differ",
          needLogin: "🔒 Enter your student ID first", resume: "Resumed where you stopped (slide {n})", summary: "Summary",
          task: "Task", tries: "Tries", first: "1st try", result: "Result", ok: "○ Correct", ng: "× Not yet", none: "– Not answered", polled: "○ Answered",
          test: "Final test", score: "{c} / {t} correct ({p} points)", pass: "Passed", fail: "Not passed (pass mark {p})", unanswered: "{n} question(s) not answered yet",
          code: "Certificate code", copy: "📋 Copy", copied: "Copied", forms: "📝 Open the submission page", pdf: "📄 Save a copy (PDF)",
          noKey: "The material has no teacher's key, so no certificate code can be made", inCode: "Information in the code", certNo: "Certificate No.",
          howto: "Copy the code and paste it into {where}. Only the teacher can read it",
          course: "Course", time: "Date", tasks: "Tasks", duration: "Study time", minutes: "{n} min", making: "Making the code…",
          certTitle: "CERTIFICATE", certSub: "of Completion", certBody: "This is to certify that the above student has completed this material.",
          certNote: "The contents of this copy are encrypted in the code and QR code above. The teacher opens them with the private key. Editing this copy does not change the code.",
          saved: "The PDF was saved", user: "Student ID: {id}", change: "Change the student ID",
          seen: "Slides seen", unseen: "Some slides have not been seen yet: {list}", notDone: "Some tasks are not answered correctly yet: {list}",
          notYet: "Go through the whole material to get the certificate code", reset: "Erase the record of this ID and start over", resetConfirm: "Press again to erase the record of {id} (cannot be undone)", resetDone: "The record of {id} was erased. Check the ID and press [Start]", broken: "The record had been altered, so you start from the beginning",
          testThere: "Take the final test in {where}", testThereHow: "1. [📋 Copy] the certificate code\n2. [📝 Open the submission page]\n3. Answer the test, paste the code into its field, and submit once",
          testThereHowNoUrl: "1. [📋 Copy] the certificate code\n2. Answer the test at the submission place, paste the code into its field, and submit once",
          practice: "This score is for practice (grades come from {where})",
          where: "the quiz of the school system",
          pdfThere: "Submit the certificate by attaching the PDF copy to {where}", pdfHow: "1. [📄 Save a copy (PDF)] to save the certificate PDF\n2. Attach the saved PDF to {where} and send it",
          pdfHowto: "Save it with [📄 Save a copy (PDF)] and attach it to {where}. Only the teacher can read the code and QR code", whereMail: "an e-mail to the teacher",
          pdfConfirm: "Did you submit the certificate PDF? If not, save it with [📄 Save a copy (PDF)] and send it attached to an e-mail before finishing.",
          finish: "✅ Finish", endTitle: "Well done", endTab: "You may close this tab (window) now.",
          endBack: "← Back to the material", confirm: "Did you submit the certificate code? If not, [📋 Copy] it and paste it into the submission form before finishing.",
          confirmYes: "Submitted (finish)", confirmNo: "Back", theEnd: "This is the end (close with [✅ Finish] on the summary)", close: "✅ Close", closeHint: "This is the end (close with [✅ Close] at the top right)", theEndPlain: "This is the end", wait: "⏳ You can go on in {n} s", loginHere: "Enter your student ID to get the certificate code" }
  };
  const lang = () => (ASL.state && ASL.state.lang) || document.documentElement.lang || "ja";
  const t = (k, v) => { const L = TXT[lang()] || TXT.ja; let s = L[k] || TXT.ja[k]; for (const n of Object.keys(v || {})) s = s.split("{" + n + "}").join(v[n]); return s; };
  const byPdf = () => String(C.conf.courseSubmitHow || "") === "pdf";              // 提出の仕方: "paste" (コードを小テストに貼る。既定) / "pdf" (控えの PDF をメールに添付。0.40.0)
  const where = () => String(C.conf.courseSubmitName || "").trim() || t(byPdf() ? "whereMail" : "where");   // 提出先の名前 (設定。空なら学務情報システムの小テスト / 講師宛てのメール)
  const submitUrl = () => String((C.course && (C.course.submit || C.course.forms)) || C.conf.courseSubmitUrl || C.conf.courseFormsUrl || "");   // forms= は前の名前
  const no = (v) => v === false || v === 0 || /^(no|false|off|0)$/i.test(String(v == null ? "" : v));
  const yes = (v) => !no(v);
  const C = { conf: {}, on: false, course: null, summaries: {}, sid: "", name: "", rec: null, key: "", ctx: null, wait: {},
              items: [], sl: null, cur: null, hash: 0, quizIds: [] };

  // ---------- 保存 (この PC の中だけ) ----------
  function load(key) {
    if (ASL.state.html) {
      return new Promise((resolve) => {
        C.wait[key] = resolve;
        C.ctx.send("load", { key });
        setTimeout(() => { if (C.wait[key]) { delete C.wait[key]; resolve(null); } }, 4000);
      });
    }
    try { const s = window.localStorage.getItem(key); return Promise.resolve(s ? JSON.parse(s) : null); } catch (e) { return Promise.resolve(null); }
  }
  function save(key, value) {
    const s = JSON.stringify(value);
    if (ASL.state.html) { C.ctx.send("save", { key, value: s }); return; }
    try { window.localStorage.setItem(key, s); } catch (e) { /* 保存できない (プライベートの窓など)。開いている間は覚えている */ }
  }
  const recKey = (sid) => "asl-learning/" + C.key + "/" + sid;
  // 記録には印 (HMAC-SHA256) を付けて置き、印が合わなければ使わない (保存した JSON を書き換えるだけのずるを止める。
  // 鍵はページの中で作るので、ページを読み解けば作れる。サーバーなしの限界)
  const subtle = () => (window.crypto || globalThis.crypto).subtle;
  const utf8 = (x) => new TextEncoder().encode(x);
  async function macKey() {
    if (!C.mac) {
      const raw = await subtle().digest("SHA-256", utf8("asl-learning-1|" + C.key + "|" + (C.conf.certKey || "") + "|" + C.hash));
      C.mac = await subtle().importKey("raw", raw, { name: "HMAC", hash: "SHA-256" }, false, ["sign", "verify"]);
    }
    return C.mac;
  }
  async function wrap(rec) {
    const body = JSON.stringify(rec);
    return { v: 2, body, mac: Cert.b64(new Uint8Array(await subtle().sign("HMAC", await macKey(), utf8(body)))) };
  }
  async function unwrap(w) {         // 印が合えば記録、合わなければ false、無ければ null
    if (!w) return null;
    try {
      if (w.v !== 2 || !(await subtle().verify("HMAC", await macKey(), Cert.unb64(w.mac), utf8(w.body)))) return false;
      return JSON.parse(w.body);
    } catch (e) { return false; }
  }
  function store() {
    if (!C.rec) return;
    C.rec.updated = new Date().toISOString();
    const key = recKey(C.sid || ANON), snap = JSON.parse(JSON.stringify(C.rec));
    C.pending = (C.pending || 0) + 1;                       // 確かめ (probe の idle) 用に、終わっていない仕事を数える
    C.saving = (C.saving || Promise.resolve()).then(async () => save(key, await wrap(snap))).finally(() => { C.pending--; });   // 順に書く
  }

  // ---------- 在籍番号 ----------
  function host() {
    let h = $("course");
    if (!h) { h = document.createElement("div"); h.id = "course"; $("stage").insertBefore(h, $("subtitle")); }
    return h;
  }
  function panel(cls) {
    const p = document.createElement("div"); p.className = "course-panel " + (cls || "");
    p.addEventListener("mousedown", (e) => e.stopPropagation());
    p.addEventListener("wheel", (e) => e.stopPropagation());
    p.addEventListener("contextmenu", (e) => e.stopPropagation());
    return p;
  }
  const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
  function button(label, fn, cls) { const b = el("button", "course-btn " + (cls || ""), label); b.addEventListener("click", (e) => { e.stopPropagation(); fn(); }); return b; }
  function validId(s) {
    const pat = String(C.conf.courseIdPattern || "");
    if (pat) { try { return new RegExp(pat).test(s); } catch (e) { /* 正規表現の誤りは形を問わない */ } }
    return /^[A-Z0-9-]{1,32}$/.test(s);
  }
  const on = (v) => v === true || v === 1 || /^(yes|true|on|1)$/i.test(String(v == null ? "" : v));   // 既定が「入れない」の項目
  const askName = () => on(C.conf.certName);
  const confirmId = () => on(C.conf.courseConfirmId);     // 在籍番号を 2 回入れる (打ち間違いで他の人の番号にならないように)
  const normId = (s) => String(s || "").normalize("NFKC").trim().toUpperCase();   // 全角 (ｆ２５ａ…) も半角の大文字に
  function showLogin() {
    const h = host(); h.innerHTML = "";
    // 始める前は［クリックして始めます］(#start) が舞台の上を覆うので、在籍番号の欄をクリックすると発表が始まってしまった。
    // 聞いている間はパネルを #start より前に出し、#start の文字の箱は隠す (在籍番号を入れたら始める = loginNow)
    h.classList.add("front"); if ($("root")) $("root").classList.add("course-login");
    const p = panel("login");
    p.appendChild(el("div", "course-title", (C.course && C.course.title) || ""));
    loginForm(p, t("login"), true);
    h.appendChild(p);
    requestAnimationFrame(() => { p.classList.add("on"); const i = p.querySelector(".course-input"); try { if (i) i.focus(); } catch (e) { /* ignore */ } });
  }
  function loginForm(p, question, withReset) {
    p.appendChild(el("div", "course-q", question));
    const sid = el("input", "course-input"); sid.placeholder = t("sid"); sid.autocomplete = "off"; sid.value = C.lastSid || "";
    p.appendChild(sid);
    let sid2 = null;                              // 確認の欄 (courseConfirmId)。前回の番号は入れておかない
    if (confirmId()) { sid2 = el("input", "course-input course-confirm"); sid2.placeholder = t("sidAgain"); sid2.autocomplete = "off"; p.appendChild(sid2); }
    let nm = null;
    if (askName()) { nm = el("input", "course-input"); nm.placeholder = t("name"); nm.value = C.lastName || ""; p.appendChild(nm); }
    const msg = el("div", "course-msg"); p.appendChild(msg);
    const checked = () => {                       // 形と確認の欄を確かめた在籍番号 (だめなら "" で、理由を msg に)
      const id = normId(sid.value);
      msg.classList.remove("ok");
      if (!validId(id)) { msg.textContent = t("badId"); return ""; }
      if (sid2 && normId(sid2.value) !== id) { msg.textContent = t("idMismatch"); try { sid2.focus(); } catch (e) { /* ignore */ } return ""; }
      return id;
    };
    const go = () => {
      const id = checked(); if (!id) return;
      login(id, nm ? String(nm.value || "").normalize("NFKC").trim() : "");
    };
    sid.addEventListener("keydown", (e) => {
      if (e.key !== "Enter") return;
      e.preventDefault();
      if (sid2 && !sid2.value) { try { sid2.focus(); } catch (e2) { /* ignore */ } } else go();   // 1 つ目で Enter なら確認の欄へ
    });
    if (sid2) sid2.addEventListener("keydown", (e) => { if (e.key === "Enter") { e.preventDefault(); go(); } });
    const demo = String(C.conf.courseDemoId || "").trim();
    if (demo) {                                   // デモ (courseDemoId): 1 字ずつ打って、少し見せてから始める
      sid.value = ""; let i = 0;
      const typeOne = () => {
        if (!sid.isConnected) return;
        if (i < demo.length) { sid.value += demo[i++]; setTimeout(typeOne, 150); }
        else setTimeout(() => { if (sid.isConnected) { if (sid2) sid2.value = demo; go(); } }, 1200);
      };
      setTimeout(typeOne, 1500);
    }
    if (nm) nm.addEventListener("keydown", (e) => { if (e.key === "Enter") { e.preventDefault(); go(); } });
    p.appendChild(button(t("start"), go, "primary"));
    // ［この在籍番号の記録を消して最初から］(記録をリセットする)。押し間違いで消えないよう 2 回押させる。
    // 記録は見ている PC の中だけにあり、消してもずるにはならない (マニュアル「受講生にできてしまうこと」)。
    // 消したら始めずに在籍番号の画面のまま「… の記録を消しました」(0.35.1)。
    // 番号を確かめて［始める］を押してもらう (消すつもりで別の番号を入れていたときに気づける)
    if (withReset) {
      let armed = "";
      const rb = button(t("reset"), () => {
        const id = checked(); if (!id) { armed = ""; rb.textContent = t("reset"); return; }
        if (armed !== id) { armed = id; rb.textContent = t("resetConfirm", { id }); msg.textContent = ""; return; }
        save(recKey(id), null);                    // null を書くと、読むときに「記録なし」= 最初から (ブラウザも MATLAB の発表窓も)
        armed = ""; rb.textContent = t("reset");
        msg.textContent = t("resetDone", { id }); msg.classList.add("ok");
        try { sid.focus(); } catch (e) { /* ignore */ }
      }, "reset");
      sid.addEventListener("input", () => { if (armed) { armed = ""; rb.textContent = t("reset"); } });   // 番号を変えたら 1 回目からやり直し
      p.appendChild(rb);
    }
  }
  const fresh = (id) => ({ v: 1, course: C.course ? C.course.id : "", sid: id, started: new Date().toISOString(), events: [], quiz: null, seen: {},
                           seed: Math.random().toString(36).slice(2) });
  async function loadRec(id) {
    const r = await unwrap(await load(recKey(id)));
    if (r === false && ASL.flashHud) ASL.flashHud(t("broken"));
    return r && r.v === 1 ? r : null;
  }
  // 記録を開いて続きから (id = "" はまだ在籍番号を聞いていないとき。まとめで聞く設定)
  async function openRecord(id) {
    C.loading = (C.loading || 0) + 1;
    try { await openRecordNow(id); } finally { C.loading--; }
  }
  async function openRecordNow(id) {
    C.rec = (await loadRec(id || ANON)) || fresh(id);
    C.rec.seen = C.rec.seen || {};
    C.rec.sessions = (C.rec.sessions || 0) + 1;
    C.rec.seed = C.rec.seed || Math.random().toString(36).slice(2);
    if (QA) { QA.setSeed(C.rec.seed); if (C.rec.quiz) QA.restore(C.rec.quiz); }
    store();
    if (C.sl) enterSlide(C.sl);
    const f = C.rec.quiz ? C.rec.quiz.frontier | 0 : 0;
    if (f > 1 && ASL.state.slide < f) { if (ASL.flashHud) ASL.flashHud(t("resume", { n: f })); ASL.goto(f, 0); }
  }
  async function login(id, name) {
    C.loading = (C.loading || 0) + 1;
    try { await loginNow(id, name); } finally { C.loading--; }
  }
  async function loginNow(id, name) {
    const anon = C.rec && !C.rec.sid ? C.rec : null;        // まとめで聞いたとき: それまでの記録をこの在籍番号に移す
    C.sid = id; C.name = name;
    save("asl-learning/last", { sid: id, name });
    const h = host(); h.innerHTML = ""; h.classList.remove("front"); if ($("root")) $("root").classList.remove("course-login");
    if (anon) {
      C.rec = merge(await loadRec(id), anon, id);       // 選択肢の並びは、それまでの (在籍番号なしの) 種のまま
      save(recKey(ANON), null);
    } else await openRecord(id);
    if (name) C.rec.name = name;
    store();
    if (!anon && C.sl) refresh();
    else if (C.cur) { const sm = C.cur; C.cur = null; C.cur = sm; render(sm); }
    C.ctx.send("login", { slide: ASL.state.slide });      // MATLAB へは在籍番号を送らない (記録のファイルの名前だけに使う)
    if (!ASL.state.started && ASL.start) ASL.start();    // 在籍番号を入れた (Enter・クリック) のを「始める」とする
  }
  function merge(old, cur, id) {          // 見たスライドは合わせ、答えは今の記録を使う
    const r = Object.assign({}, cur, { sid: id });
    if (old) {
      r.started = old.started < cur.started ? old.started : cur.started;
      r.events = (old.events || []).concat(cur.events || []);
      r.seen = Object.assign({}, old.seen || {}, cur.seen || {});
      for (const k of Object.keys(old.seen || {})) r.seen[k] = Math.max(old.seen[k] || 0, (cur.seen || {})[k] || 0);
      r.sessions = (old.sessions || 0) + (cur.sessions || 0);
    }
    return r;
  }
  const ANON = "_anon";
  const askWhen = () => (String(C.conf.courseAskId) === "summary" ? "summary" : "start");
  const needLogin = () => C.on && askWhen() === "start" && !C.sid;

  // ---------- 見たスライド (courseMinSec 秒いたら見たことにする) ----------
  const minSec = () => Math.max(0, +C.conf.courseMinSec || 0);
  const isSeen = (k) => !!(C.rec && C.rec.seen && C.rec.seen[k] >= 1);
  function enterSlide(sl) {
    clearTimeout(C.seenTimer);
    if (!C.rec || !sl) return;
    C.enterAt = performance.now();
    if (isSeen(sl.k)) return;
    const mark = () => { if (C.rec && C.sl === sl) { C.rec.seen[sl.k] = 1; store(); if (C.cur) render(C.cur); } };
    if (minSec() > 0) C.seenTimer = setTimeout(mark, minSec() * 1000); else mark();
  }
  // まとめより前の、解説でないスライド (これを全部見て、課題に正解するとコードが出る)
  function required(sm) {
    const n = ASL.state.tl.slides.length, upto = Math.min(n, (sm && sm.slide) || (C.sl ? C.sl.k : n));
    const ex = ASL.quiz ? ASL.quiz.explainSlides : new Set(), out = [];
    for (let k = 1; k <= upto; k++) if (!ex.has(k)) out.push(k);
    return out;
  }
  function done(sm) {
    const need = sm && no(sm.seen) ? [] : required(sm).filter((k) => k !== (sm && sm.slide));
    const unseen = need.filter((k) => !isSeen(k));
    const all = ASL.quiz ? ASL.quiz.all() : [], passed = ASL.quiz ? ASL.quiz.passed : {};
    const ex = ASL.quiz ? ASL.quiz.explainSlides : new Set();
    const todo = all.filter((q) => q.slide <= ((sm && sm.slide) || 1e9) && !ex.has(q.slide) && !passed[q.id]).map((q) => q.slide);
    return { unseen, todo: [...new Set(todo)], seen: need.length - unseen.length, total: need.length, ok: !unseen.length && !todo.length };
  }

  // ---------- 記録 ----------
  function onQuiz(ev) {
    if (!C.rec) return;
    if (ev.type === "answer") C.rec.events.push({ q: ev.quiz, c: ev.choice, ok: ev.correct, a: ev.attempt, s: ev.sec, t: ev.at, auto: ev.auto || undefined });
    else C.rec.events.push({ type: ev.type, q: ev.quiz, f: ev.frontier, t: new Date().toISOString() });
    C.rec.quiz = JSON.parse(JSON.stringify(ASL.quiz.snapshot()));
    store();
    if (C.cur) render(C.cur);
  }

  // ---------- まとめ ----------
  function tally(sm) {
    const all = ASL.quiz ? ASL.quiz.all() : [], res = ASL.quiz ? ASL.quiz.res : {}, att = ASL.quiz ? ASL.quiz.att : {}, passed = ASL.quiz ? ASL.quiz.passed : {};
    const firstOk = {};
    for (const e of (C.rec ? C.rec.events : [])) if (e.q && e.a === 1 && firstOk[e.q] == null) firstOk[e.q] = e.ok === true;
    const tasks = all.filter((q) => !q.group).map((q) => ({ id: q.id, q: q.q, slide: q.slide, poll: q.answer === 0, attempts: att[q.id] || 0,
      answered: !!(res[q.id] && res[q.id].choice) || !!passed[q.id], passed: !!passed[q.id],
      correct: q.answer > 0 && !!(res[q.id] && res[q.id].correct === true), first: firstOk[q.id] === true }));
    let test = null;
    if (sm.test) {
      const qs = all.filter((q) => String(q.group || "") === String(sm.test));
      const c = qs.filter((q) => res[q.id] && res[q.id].correct === true).length;
      const ans = qs.filter((q) => res[q.id] && res[q.id].choice).length;
      const p = qs.length ? Math.round(100 * c / qs.length) : 0;
      test = { correct: c, total: qs.length, answered: ans, points: p, pass: sm.pass == null || sm.pass === "" ? null : +sm.pass };
      test.passed = test.pass == null ? null : p >= test.pass;
    }
    return { tasks, test };
  }
  function fieldsOf(sm, tl) {
    const f = { sid: C.sid };
    const c = C.conf;
    if (on(c.certCourse) && C.course) f.course = { id: C.course.id, hash: C.hash };
    if (on(c.certScore) && tl.test) f.score = { correct: tl.test.correct, total: tl.test.total, pass: tl.test.pass };
    if (on(c.certTime)) { const d = new Date(); d.setSeconds(0, 0); f.time = d.toISOString(); }
    if (on(c.certTasks)) f.tasks = tl.tasks.map((x) => ({ attempts: x.attempts, passed: x.passed, first: x.first, answered: x.answered }));
    if (askName() && C.name) f.name = C.name;
    if (on(c.certDuration) && C.rec) f.duration = Math.max(0, Math.round((Date.now() - Date.parse(C.rec.started)) / 60000));
    if (yes(c.certSeen) && tl.done) f.seen = { seen: tl.done.seen, total: tl.done.total };
    return f;
  }
  // コードの項目が同じなら前に作ったコードを使う (日時は除いて比べる。開くたびに変わらない)
  async function codeFor(sm, tl) {
    if (!C.conf.certKey || !Cert || !C.sid) return null;
    const f = fieldsOf(sm, tl), same = JSON.stringify(Object.assign({}, f, { time: 0, duration: 0 }));
    const old = C.rec && C.rec.cert;
    if (old && old.same === same && old.kid === C.conf.certKid) return old;
    C.pending = (C.pending || 0) + 1;
    let code;
    try { code = await Cert.seal(f, C.conf.certKey); } finally { C.pending--; }
    const cert = { code, no: await Cert.certNo(code), fields: f, same, kid: C.conf.certKid };
    if (C.rec) { C.rec.cert = cert; store(); }
    return cert;
  }
  function fieldLines(f) {
    const out = [[t("sid"), f.sid]];
    if (f.name) out.push([t("name"), f.name]);
    if (f.course) out.push([t("course"), (C.course && C.course.title ? C.course.title + " (" + f.course.id + ")" : f.course.id)]);
    if (f.score) out.push([t("test"), t("score", { c: f.score.correct, t: f.score.total, p: f.score.total ? Math.round(100 * f.score.correct / f.score.total) : 0 })
      + (f.score.pass == null ? "" : "  " + (f.score.total && 100 * f.score.correct / f.score.total >= f.score.pass ? t("pass") : t("fail", { p: f.score.pass })))]);
    if (f.tasks) out.push([t("tasks"), f.tasks.filter((x) => x.passed).length + " / " + f.tasks.length]);
    if (f.seen) out.push([t("seen"), f.seen.seen + " / " + f.seen.total]);
    if (f.duration != null) out.push([t("duration"), t("minutes", { n: f.duration })]);
    if (f.time) out.push([t("time"), new Date(f.time).toLocaleString(lang() === "en" ? "en-GB" : "ja-JP", { dateStyle: "medium", timeStyle: "short" })]);
    return out;
  }
  async function render(sm) {
    const h = host(); h.innerHTML = "";
    const p = panel("summary");
    const at = String(sm.at || "0.03,0.04,0.76").split(/[\s,]+/).map(Number);       // 右下のキャラクターと HUD を隠さない
    const [x0, y0] = ASL.toStage(at[0], at[1]), [x1] = ASL.toStage(at[0] + (at[2] || 0.76), at[1]);
    Object.assign(p.style, { left: x0 + "px", top: y0 + "px", width: (x1 - x0) + "px" });
    p.appendChild(el("div", "course-title", sm.title || t("summary")));
    if (C.sid) p.appendChild(el("div", "course-user", t("user", { id: C.sid }) + (C.name ? "　" + C.name : "")));
    const tl = tally(sm);
    tl.done = done(sm);
    const cols = el("div", "course-cols"); p.appendChild(cols);
    const left = el("div", "course-col"), right = el("div", "course-col"); cols.appendChild(left); cols.appendChild(right);
    if (tl.tasks.length) {
      const tb = el("table", "course-table"), hr = el("tr");
      [t("task"), t("tries"), t("first"), t("result")].forEach((s) => hr.appendChild(el("th", null, s)));
      tb.appendChild(hr);
      tl.tasks.forEach((x, i) => {
        const tr = el("tr");
        const q = String(x.q || x.id); tr.appendChild(el("td", "q", (i + 1) + ". " + (q.length > 26 ? q.slice(0, 25) + "…" : q)));
        tr.appendChild(el("td", "n", String(x.attempts)));
        tr.appendChild(el("td", "n", x.poll || !x.attempts ? "–" : (x.first ? "○" : "×")));
        tr.appendChild(el("td", x.passed ? "ok" : "ng", x.poll ? (x.answered ? t("polled") : t("none")) : (x.correct ? t("ok") : (x.attempts ? t("ng") : t("none")))));
        tb.appendChild(tr);
      });
      left.appendChild(tb);
    }
    if (tl.test) {
      const s = el("div", "course-score");
      s.appendChild(el("div", "label", t("test")));
      s.appendChild(el("div", "value", t("score", { c: tl.test.correct, t: tl.test.total, p: tl.test.points })));
      if (tl.test.passed != null) s.appendChild(el("div", "judge " + (tl.test.passed ? "ok" : "ng"), tl.test.passed ? t("pass") : t("fail", { p: tl.test.pass })));
      if (tl.test.answered < tl.test.total) s.appendChild(el("div", "warn", t("unanswered", { n: tl.test.total - tl.test.answered })));
      s.appendChild(el("div", "muted", t("practice", { where: where() })));
      left.appendChild(s);
    } else if (C.conf.certKey) {                            // まとめテストは提出先 (学務情報システムの小テスト。大学のサーバーで採点) で
      const s = el("div", "course-next");
      s.appendChild(el("div", "label", t(byPdf() ? "pdfThere" : "testThere", { where: where() })));
      s.appendChild(el("div", "how", byPdf() ? t("pdfHow", { where: where() }) : t(submitUrl() ? "testThereHow" : "testThereHowNoUrl")));   // 提出先の URL が無ければ［提出先を開く］の手順を出さない
      left.appendChild(s);
    }
    const box = el("div", "course-code"); right.appendChild(box);
    box.appendChild(el("div", "label", t("code")));
    if (!C.conf.certKey) box.appendChild(el("div", "warn", t("noKey")));
    else if (!tl.done.ok) {
      box.appendChild(el("div", "warn", t("notYet")));
      if (tl.done.unseen.length) box.appendChild(el("div", "muted", t("unseen", { list: tl.done.unseen.join(", ") })));
      if (tl.done.todo.length) box.appendChild(el("div", "muted", t("notDone", { list: tl.done.todo.join(", ") })));
    } else if (!C.sid) {
      if (askWhen() === "summary") loginForm(box, t("loginHere")); else box.appendChild(el("div", "warn", t("needLogin")));
    } else {
      const wait = el("div", "muted", t("making")); box.appendChild(wait);
      h.appendChild(p); requestAnimationFrame(() => p.classList.add("on"));
      const cert = await codeFor(sm, tl);
      if (C.cur !== sm || !p.parentNode) return;
      wait.remove();
      box.appendChild(el("div", "code", cert.code));
      box.appendChild(el("div", "no", t("certNo") + "  " + cert.no));
      const acts = el("div", "course-acts"); box.appendChild(acts);
      const note = el("div", "course-msg");
      const url = submitUrl();
      if (byPdf()) {                                   // PDF を添付して提出: 保存のボタンを先に、目立たせる
        acts.appendChild(button(t("pdf"), () => savePdf(cert, sm, note), "primary"));
        acts.appendChild(button(t("copy"), () => copy(cert.code, note)));
      } else {
        acts.appendChild(button(t("copy"), () => copy(cert.code, note), "primary"));
        if (url) acts.appendChild(button(t("forms"), () => openUrl(url), "primary"));
        acts.appendChild(button(t("pdf"), () => savePdf(cert, sm, note)));
      }
      acts.appendChild(button(t("finish"), () => finish(acts), "finish"));
      box.appendChild(note);
      box.appendChild(el("div", "muted", t(byPdf() ? "pdfHowto" : "howto", { where: where() })));
      const inf = el("div", "course-fields"); inf.appendChild(el("div", "label", t("inCode")));
      for (const [k, v] of fieldLines(cert.fields)) { const r = el("div", "row"); r.appendChild(el("span", "k", k)); r.appendChild(el("span", "v", String(v))); inf.appendChild(r); }
      box.appendChild(inf);
      return;
    }
    h.appendChild(p); requestAnimationFrame(() => p.classList.add("on"));
  }
  function used(what) { if (C.rec && C.rec.cert) { C.rec.cert[what] = true; store(); } }
  // 終了: コードをまだコピーも保存もしていなければ一度だけ確かめる。発表窓 (MATLAB) は窓を閉じ、ブラウザは終わりの画面
  function finish(acts) {
    const c = C.rec && C.rec.cert;
    if (c && !c.copied && !c.saved && !C.asked && acts) {
      C.asked = true;
      const q = el("div", "course-confirm");
      q.appendChild(el("div", "warn", t(byPdf() ? "pdfConfirm" : "confirm")));
      const a = el("div", "course-acts"); q.appendChild(a);
      a.appendChild(button(t("confirmYes"), () => finish(null), "primary"));
      a.appendChild(button(t("confirmNo"), () => q.remove()));
      acts.parentNode.insertBefore(q, acts.nextSibling);      // ボタンのすぐ下 (見える所) に
      if (q.scrollIntoView) q.scrollIntoView({ block: "nearest" });
      return;
    }
    // まとめの後にまだスライド (演習課題の案内など) があれば、閉じずにそれを見せ、右上に［✅ 閉じる］を出す。読み終えても自動では
    // 閉じない (最後のスライドに行く前に HTML が閉じてしまうため。閉じるボタンで、視聴者が閉じたいときに閉じる)
    const k = ASL.state.slide;
    if (k && !lastSlide(k) && ASL.nextSlide) {
      C.closing = true;
      ASL.nextSlide();                                          // → と同じ道 (クイズの関所・解説だけのスライドを飛ばす を通る)
      if (ASL.state.slide !== k) return;
      C.closing = false;                                        // 進めなかった (1 枚を見る時間の下限など)。知らせは onHold が出す
      return;
    }
    endNow();
  }
  function endNow() {
    C.closing = false; C.ended = true;
    C.ctx.send("finish", { slide: ASL.state.slide });
    const h = host(); h.innerHTML = "";
    const p = panel("end");
    p.appendChild(el("div", "course-title", t("endTitle")));
    if (C.course && C.course.title) p.appendChild(el("div", "course-q", C.course.title));
    p.appendChild(el("div", "course-q", t("endTab")));
    p.appendChild(button(t("endBack"), () => { C.ended = false; h.innerHTML = ""; C.cur = null; stepTo(ASL.state.step || 0); }));
    h.appendChild(p);
    requestAnimationFrame(() => p.classList.add("on"));
    if (!ASL.state.html) { try { window.close(); } catch (e) { /* 開いたのがスクリプトでなければ閉じない */ } }
  }
  // 解説だけのスライドを除いた最後のスライドか
  function lastSlide(k) {
    const ex = ASL.quiz ? ASL.quiz.explainSlides : new Set(), n = ASL.state.tl.slides.length;
    if (ex.has(k)) return false;
    for (let j = k + 1; j <= n; j++) if (!ex.has(j)) return false;
    return true;
  }
  function copy(text, note) {
    const done = () => { note.textContent = t("copied"); used("copied"); };
    if (ASL.state.html) { C.ctx.send("copy", { text }); done(); return; }
    const fallback = () => {
      const ta = el("textarea"); ta.value = text; ta.style.position = "fixed"; ta.style.opacity = "0"; document.body.appendChild(ta);
      ta.select(); try { document.execCommand("copy"); done(); } catch (e) { /* ignore */ } ta.remove();
    };
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(text).then(done, fallback); else fallback();
  }
  function openUrl(u) {
    if (!/^https:\/\//i.test(u)) return;                       // 提出先は https だけ
    if (ASL.state.html) C.ctx.send("open", { url: u }); else window.open(u, "_blank", "noopener");
  }

  // ---------- 控えの PDF (A4 横。字は画像に描き、QR コードは図形で) ----------
  function drawCert(cert) {
    const W = 2339, H = 1654, cv = document.createElement("canvas"); cv.width = W; cv.height = H;
    const g = cv.getContext("2d"), font = '"BIZ UDPGothic", "Yu Gothic", "Hiragino Sans", "Noto Sans CJK JP", "Noto Sans JP", sans-serif';
    g.fillStyle = "#fff"; g.fillRect(0, 0, W, H);
    g.strokeStyle = "#008855"; g.lineWidth = 18; g.strokeRect(60, 60, W - 120, H - 120);
    g.lineWidth = 4; g.strokeRect(100, 100, W - 200, H - 200);
    g.fillStyle = "#1a1a1a"; g.textAlign = "center";
    g.font = "700 120px " + font; g.fillText(t("certTitle"), W / 2, 300);
    g.font = "400 48px " + font; g.fillStyle = "#555"; g.fillText(t("certSub"), W / 2, 375);
    if (C.course && C.course.title) { g.font = "700 64px " + font; g.fillStyle = "#1a1a1a"; g.fillText(C.course.title + (C.course.term ? "（" + C.course.term + "）" : ""), W / 2, 500); }
    g.textAlign = "left";
    let y = 640;
    for (const [k, v] of fieldLines(cert.fields)) {
      g.font = "400 46px " + font; g.fillStyle = "#555"; g.fillText(k, 240, y);
      g.font = "700 54px " + font; g.fillStyle = "#1a1a1a"; g.fillText(String(v), 640, y);
      y += 82;
    }
    g.font = "400 44px " + font; g.fillStyle = "#1a1a1a"; g.fillText(t("certBody"), 240, y + 40);
    if (C.course && C.course.teacher) { g.textAlign = "right"; g.font = "400 46px " + font; g.fillText(C.course.teacher, W - 760, y + 140); g.textAlign = "left"; }
    g.font = "700 40px " + font; g.fillStyle = "#555"; g.fillText(t("certNo") + "  " + cert.no, 240, H - 350);
    g.font = '400 34px "Consolas", "DejaVu Sans Mono", monospace'; g.fillStyle = "#1a1a1a";
    const groups = cert.code.split("-"), lines = [];                // 5 文字の組の切れ目で折り返す
    for (let i = 0; i < groups.length; i += 10) lines.push(groups.slice(i, i + 10).join("-") + (i + 10 < groups.length ? "-" : ""));
    lines.forEach((ln, i) => g.fillText(ln, 240, H - 290 + i * 46));
    g.font = "400 30px " + font; g.fillStyle = "#666"; g.fillText(t("certNote"), 240, H - 120);
    return cv;
  }
  async function savePdf(cert, sm, note) {
    const cv = drawCert(cert);
    const blob = await new Promise((r) => cv.toBlob(r, "image/jpeg", 0.9));
    const jpeg = new Uint8Array(await blob.arrayBuffer());
    const qr = Cert.qr(cert.code);
    const bytes = Cert.pdf({ jpeg, imgW: cv.width, imgH: cv.height, pageW: 842, pageH: 595, qr, qrBox: [842 - 72 - 170, 595 - 72 - 170 - 30, 170],
                             title: t("certTitle").replace(/\s/g, "") + " " + C.sid, subject: cert.code, keywords: cert.no });
    const name = "certificate_" + ((C.course && C.course.id) || "asl") + "_" + C.sid + ".pdf";
    used("saved");
    if (ASL.state.html) { C.ctx.send("savePdf", { name, data: Cert.b64(bytes) }); note.textContent = ""; return; }
    const a = document.createElement("a"); a.href = URL.createObjectURL(new Blob([bytes], { type: "application/pdf" })); a.download = name;
    document.body.appendChild(a); a.click(); setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 1000);
    note.textContent = t("saved");
  }

  function stepTo(step) {
    const due = C.items.filter((i) => i.kind === "summary" && step >= i.from).pop();
    const qz = $("quiz"); if (qz) qz.style.visibility = due ? "hidden" : "";     // 同じスライドのクイズはまとめの下に隠す
    if (due) { if (C.cur !== due) { C.cur = due; render(due); } }
    else if (C.cur) { C.cur = null; if (!needLogin()) host().innerHTML = ""; }
    if (C.closing && !C.cur && !C.ended) closer();
  }
  // ［終了する］の後のスライドの右上の［✅ 閉じる］
  function closer() {
    const h = host();
    if (h.querySelector(".course-panel.closer")) return;
    const p = panel("closer");
    p.appendChild(button(t("close"), () => endNow(), "primary"));
    h.appendChild(p);
    requestAnimationFrame(() => p.classList.add("on"));
  }

  ASL.plugins.register("course", (ctx) => {
    C.ctx = ctx;
    return {
      onTimeline: async (tl) => {
        C.conf = tl.config || {}; C.closing = false; C.course = null; C.sid = ""; C.name = ""; C.rec = null; C.cur = null; C.items = [];
        let any = false;
        for (const sl of tl.slides || []) for (const it of ASL.plugins.items(sl, "course")) { any = true; if (it.kind === "course" && !C.course) C.course = it; }
        C.on = any;
        C.quizIds = (ASL.quiz ? ASL.quiz.all() : []).map((q) => q.id);
        C.key = ((C.course && C.course.id) || String(tl.title || "talk")).replace(/[^\w.-]/g, "_");
        C.hash = Cert ? Cert.courseHash(C.course ? C.course.id : "", C.quizIds) : 0;
        if (C.on && ASL.quiz && !C.hooked) { ASL.quiz.on(onQuiz); C.hooked = true; }
        host().innerHTML = "";
        if (!C.on) return;
        const last = await load("asl-learning/last");
        C.lastSid = last && last.sid; C.lastName = last && last.name;
        if (needLogin()) showLogin();
        else await openRecord("");                        // まとめで在籍番号を聞く: それまでの記録は在籍番号なしで
        if (C.sl) enterSlide(C.sl);
      },
      onSlide: (sl, items) => {
        C.sl = sl; C.items = items || []; C.cur = null;
        for (const it of C.items) if (it.kind === "summary") it.slide = sl.k;
        const qz = $("quiz"); if (qz) qz.style.visibility = "";
        if (needLogin()) { showLogin(); return; }
        enterSlide(sl);
        host().innerHTML = ""; stepTo(ASL.state.step || 0);
      },
      onStep: (sl, step) => { if (!needLogin()) stepTo(step); },
      // 在籍番号を入れるまで・courseMinSec 秒たつまで次のスライドへ進めない (行き先を決めるプラグインより先に聞かれる)
      onHold: ({ sl, leaving }) => {
        if (C.ended) return true;
        if (leaving && C.closing && sl && lastSlide(sl.k)) { if (ASL.flashHud) ASL.flashHud(t("closeHint")); return true; }   // ［終了する］の後、最後で →
        if (needLogin()) { if (ASL.flashHud) ASL.flashHud(t("needLogin")); return true; }
        if (leaving && C.on && sl && lastSlide(sl.k) && !(ASL.quiz && ASL.quiz.locked)) {   // 最後で → : 終わりだと知らせる
          const sum = (ASL.state.tl.slides || []).some((x) => ASL.plugins.items(x, "course").some((i) => i.kind === "summary"));
          if (ASL.flashHud) ASL.flashHud(t(sum ? "theEnd" : "theEndPlain"));
          return true;
        }
        if (!leaving || !C.rec || !sl || minSec() <= 0 || isSeen(sl.k) || (ASL.quiz && ASL.quiz.explainSlides.has(sl.k))) return false;
        const left = Math.ceil(minSec() - (performance.now() - (C.enterAt || 0)) / 1000);
        if (left <= 0) { C.rec.seen[sl.k] = 1; store(); return false; }
        if (ASL.flashHud) ASL.flashHud(t("wait", { n: left }));
        return true;
      },
      // 代理モードでまとめのスライドを読み終えたら、まとめの段階 (from。書かなければセリフの後の段階) まで進めてそこで止まる。
      // 前は読み終えると次のスライドへ行く・最後なら終わるだけで、セリフの後の段階にあるまとめ (修了の窓) が出なかった
      onBeforeLeave: async (sl) => {
        if (!C.on || !sl || !C.sl || C.sl.k !== sl.k || needLogin()) return null;
        const froms = C.items.filter((i) => i.kind === "summary").map((i) => +i.from || 0);
        if (!froms.length) return null;
        const f = Math.min(...froms);
        if ((ASL.state.step || 0) < f) ASL.goto(sl.k, f, false);
        if (ASL.state.recording) {                // 録画の間は押す人がいないので留まらない: まとめを quizAutoSec 秒見せてから次へ
          const gen = ASL.state.gen || 0;         // (0.46.1。0.35.1 から、録画がまとめのスライドで止まったまま録画の上限まで続いていた)
          await new Promise((r) => setTimeout(r, Math.max(2, +(C.conf.quizAutoSec || 6)) * 1000));
          return (ASL.state.slide === sl.k && (ASL.state.gen || 0) === gen) ? null : { stay: true };
        }
        return { stay: true };
      },
      onGate: (from) => (needLogin() || C.ended ? from : null),     // 在籍番号の前・終わりの画面の間は動かない
      onReach: () => (needLogin() || C.ended ? 0 : null),           // スライドの一覧 (0.46.0) からも動けない
      onMessage: (name, data) => {
        if (name === "loaded" && data && C.wait[data.key]) {
          const f = C.wait[data.key]; delete C.wait[data.key];
          let v = null; try { v = data.value ? JSON.parse(data.value) : null; } catch (e) { v = null; }
          f(v);
        } else if (name === "saved" && C.cur) { /* PDF を保存した (MATLAB) */ }
      },
      probe: () => ({ on: C.on, sid: C.sid, ended: !!C.ended, idle: !C.pending && !C.loading, events: C.rec ? C.rec.events.length : 0, seen: C.rec ? Object.keys(C.rec.seen || {}).filter((k) => C.rec.seen[k] >= 1).map(Number) : [], summary: C.cur ? (C.cur.title || "summary") : "",
                      code: C.rec && C.rec.cert ? C.rec.cert.code : "" })
    };
  });
  function refresh() { if (C.sl) { C.cur = null; host().innerHTML = ""; stepTo(ASL.state.step || 0); } }
})();
