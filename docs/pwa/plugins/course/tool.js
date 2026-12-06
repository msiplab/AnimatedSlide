/* 修了証の鍵と集計 (plugins/course/tool.html)。ブラウザでも、MATLAB (asl.certKeys / asl.openCertCodes が見えない uihtml で) でも使う。
   ネットワークには何も送らない。学務情報システムの小テストの回答状況の CSV (Shift_JIS) から、コード・在籍番号・氏名・解答日時・
   点数を拾い、秘密鍵で開いて表にする (ほかの CSV・Excel・表の貼り付けも、見出しの語が合えば読める)。
   window.ASLCertTool = {decode, parseText, readXlsx, submissions, openAll, toCsv}                                                   */
(function (root) {
  "use strict";
  const Cert = root.ASLCert || (typeof require !== "undefined" ? require("./cert.js") : null);
  const CODE = /ASL1[-\s]*[0-9A-Za-z][0-9A-Za-z\-\s]{20,}[0-9A-Za-z]/;

  // ---------- 表を読む ----------
  function parseText(text) {             // 貼り付け (タブ区切り) か CSV
    text = String(text || "").replace(/^﻿/, "");
    const tab = text.includes("\t");
    const rows = []; let row = [], cell = "", q = false;
    for (let i = 0; i < text.length; i++) {
      const c = text[i];
      if (q) { if (c === '"') { if (text[i + 1] === '"') { cell += '"'; i++; } else q = false; } else cell += c; continue; }
      if (c === '"' && cell === "") { q = true; continue; }
      if (c === (tab ? "\t" : ",")) { row.push(cell); cell = ""; continue; }
      if (c === "\n" || c === "\r") { if (c === "\r" && text[i + 1] === "\n") i++; row.push(cell); rows.push(row); row = []; cell = ""; continue; }
      cell += c;
    }
    if (cell !== "" || row.length) { row.push(cell); rows.push(row); }
    return rows;                          // 空の行も残す (行の番号 = ファイルの行)
  }
  // ファイルの中身 → 文字 (UTF-8 で読めなければ Shift_JIS。学務情報システムの CSV は Shift_JIS・BOM なし)
  function decode(bytes) {
    const u = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
    try { return new TextDecoder("utf-8", { fatal: true }).decode(u); } catch (e) { return new TextDecoder("shift_jis").decode(u); }
  }
  async function inflate(u) {
    const ds = new DecompressionStream("deflate-raw");
    const out = new Response(new Blob([u]).stream().pipeThrough(ds));
    return new Uint8Array(await out.arrayBuffer());
  }
  async function unzip(buf) {             // 目次 (EOCD → central directory) から名前 → 中身
    const u = new Uint8Array(buf), dv = new DataView(u.buffer, u.byteOffset, u.byteLength), td = new TextDecoder();
    let e = u.length - 22; while (e >= 0 && dv.getUint32(e, true) !== 0x06054b50) e--;
    if (e < 0) throw new Error("not a zip");
    const n = dv.getUint16(e + 10, true); let p = dv.getUint32(e + 16, true);
    const files = {};
    for (let i = 0; i < n; i++) {
      const method = dv.getUint16(p + 10, true), size = dv.getUint32(p + 20, true), nl = dv.getUint16(p + 28, true), xl = dv.getUint16(p + 30, true), cl = dv.getUint16(p + 32, true), off = dv.getUint32(p + 42, true);
      const name = td.decode(u.slice(p + 46, p + 46 + nl));
      const start = off + 30 + dv.getUint16(off + 26, true) + dv.getUint16(off + 28, true);
      const data = u.slice(start, start + size);
      files[name] = { method, data };
      p += 46 + nl + xl + cl;
    }
    return files;
  }
  const xmlText = (s) => s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&#(\d+);/g, (m, d) => String.fromCodePoint(+d)).replace(/&amp;/g, "&");
  async function readXlsx(buf) {          // 最初のシートを行の配列に (共有文字列・インライン文字列・数値)
    const files = await unzip(buf), td = new TextDecoder();
    const get = async (name) => { const f = files[name]; if (!f) return ""; return td.decode(f.method === 8 ? await inflate(f.data) : f.data); };
    const shared = [];
    for (const m of (await get("xl/sharedStrings.xml")).matchAll(/<si>([\s\S]*?)<\/si>/g)) shared.push(xmlText([...m[1].matchAll(/<t[^>]*>([\s\S]*?)<\/t>/g)].map((x) => x[1]).join("")));
    const sheetName = Object.keys(files).filter((k) => /^xl\/worksheets\/sheet\d+\.xml$/.test(k)).sort()[0];
    const rows = [];
    for (const r of (await get(sheetName)).matchAll(/<row([^>]*)>([\s\S]*?)<\/row>/g)) {
      const at = /r="(\d+)"/.exec(r[1]);
      while (at && rows.length < +at[1] - 1) rows.push([]);      // 飛んでいる行 (空の行) も数える
      const row = [];
      for (const c of r[2].matchAll(/<c([^>]*?)(?:\/>|>([\s\S]*?)<\/c>)/g)) {
        const ref = /r="([A-Z]+)\d+"/.exec(c[1]), type = /t="(\w+)"/.exec(c[1]);
        let col = 0; if (ref) for (const ch of ref[1]) col = col * 26 + ch.charCodeAt(0) - 64;
        const body = c[2] || "", v = /<v>([\s\S]*?)<\/v>/.exec(body);
        let val = "";
        if (type && type[1] === "s" && v) val = shared[+v[1]] || "";
        else if (type && type[1] === "inlineStr") val = xmlText([...body.matchAll(/<t[^>]*>([\s\S]*?)<\/t>/g)].map((x) => x[1]).join(""));
        else if (v) val = xmlText(v[1]);
        row[(col || row.length + 1) - 1] = val;
      }
      rows.push(Array.from(row, (x) => (x == null ? "" : x)));
    }
    return rows;
  }
  // 見出しの行があれば、在籍番号・氏名・解答日時・点数の列を見つける
  // 見出しのセル: 引用符 (" ” “) と前後の空白 (全角も) を取って小文字に
  const clean = (x) => String(x == null ? "" : x).replace(/["”“]/g, "").replace(/^[\s\u3000]+|[\s\u3000]+$/g, "").toLowerCase();
  const HEAD = { sid: /^(在籍番号|学籍番号|学生番号|student ?(id|number))$/, name: /^((学生)?(氏名|名前)|name|full name)$/,
                 when: /(解答日時|回答日時|提出日時|完了時刻|completion time)/,      // 完了時刻: Forms の回答の Excel
                 score: /^(点数|score)$/, correct: /^(正解数)$/ };      // 学務情報システムが採点した点
  // 見出しの行: 先頭の 10 行のうち、見出しの語 (在籍番号・氏名・日時・点数…) をいちばん多く含み、コードの無い行。それより上 (題など) は読まない
  function headerRow(rows) {
    let best = -1, score = 0;
    for (let i = 0; i < Math.min(10, rows.length); i++) {
      const cs = rows[i].map(clean);
      if (rows[i].some((x) => CODE.test(x))) break;
      const n = Object.values(HEAD).filter((re) => cs.some((c) => re.test(c))).length;
      if (n > score) { score = n; best = i; }
    }
    return best;
  }
  // 行 → 提出 {row (ファイルの行), code, sidListed (在籍番号の列), name, when, serverScore, serverCorrect}
  function submissions(rows) {
    const h = headerRow(rows), head = h >= 0 ? rows[h].map(clean) : [];
    const col = (re) => head.findIndex((c) => re.test(c));
    const cSid = col(HEAD.sid), cName = col(HEAD.name), cWhen = col(HEAD.when), cScore = col(HEAD.score), cCorrect = col(HEAD.correct);
    const out = [];
    rows.forEach((r, i) => {
      if (i <= h) return;
      const cells = r.map((x) => String(x == null ? "" : x));
      const ci = cells.findIndex((x) => CODE.test(x)); if (ci < 0) return;
      const get = (c) => (c >= 0 ? cells[c].replace(/^[\s\u3000]+|[\s\u3000]+$/g, "") : "");
      out.push({ row: i + 1, code: CODE.exec(cells[ci])[0].replace(/\s+/g, ""), sidListed: get(cSid), name: get(cName), when: get(cWhen),
                 serverScore: get(cScore), serverCorrect: get(cCorrect) });
    });
    return out;
  }
  const normId = (s) => String(s || "").normalize("NFKC").toUpperCase().replace(/[\s\-]/g, "");   // 全角・小文字・空白・- を問わない
  // 本人か: 回答の在籍番号の列 (学務情報システムのログインで決まる) とコードの在籍番号が同じか
  const accountOf = (s, sid) => (s.sidListed ? (normId(s.sidListed) === normId(sid) ? "match" : "check") : "");
  // 開いて、照らし合わせる (アカウント = メールの @ の前に在籍番号があるか、同じコード・同じ在籍番号、資料の印の違い)
  async function openAll(subs, priv, pass) {
    let key = null;
    try { key = await Cert.privateKey(priv, pass); } catch (e) { return { error: String(e.message) === "passphrase" ? "passphrase" : "key", rows: [] }; }
    const rows = [];
    for (const s of subs) {
      const r = await Cert.open(s.code, priv, pass, key);
      const f = r.fields || {};
      rows.push(Object.assign({}, s, { status: r.ok ? "ok" : r.error, sid: f.sid || "", fields: f, certNo: r.certNo || "",
        account: r.ok ? accountOf(s, f.sid) : "" }));
    }
    const count = (k) => rows.reduce((m, r) => { if (r[k]) m[r[k]] = (m[r[k]] || 0) + 1; return m; }, {});
    const byCode = count("code"), bySid = count("sid");
    const hashes = new Set(rows.filter((r) => r.fields.course).map((r) => r.fields.course.id + ":" + r.fields.course.hash));
    const mails = rows.reduce((m, r) => { if (r.code) (m[r.code] = m[r.code] || new Set()).add(normId(r.sidListed) || "row" + r.row); return m; }, {});   // 提出した人
    // 学習の時間がほかの学生の中央値の 3 割より短い (5 人以上開けたとき)。コードの日時が解答日時より 10 分以上後 (PC の時計)
    const mins = rows.filter((r) => r.status === "ok" && r.fields.duration != null).map((r) => r.fields.duration).sort((a, b) => a - b);
    const med = mins.length >= 5 ? mins[Math.floor((mins.length - 1) / 2)] : null;
    for (const r of rows) {
      r.notes = [];
      if (med != null && r.fields.duration != null && r.fields.duration < 0.3 * med) r.notes.push("shortTime");
      const sub = whenOf(r.when);
      if (r.fields.time && sub != null && Date.parse(r.fields.time) > sub + 10 * 60000) r.notes.push("timeAfter");
      if (byCode[r.code] > 1 && mails[r.code].size > 1) r.notes.push("sameCodeOthers");
      else if (byCode[r.code] > 1) r.notes.push("sameCode");
      if (r.sid && bySid[r.sid] > 1) r.notes.push("sameSid");
      if (hashes.size > 1 && r.fields.course) r.notes.push("version");
    }
    return { rows };
  }
  // 解答日時 ("2026/10/8 21:46"・"2026-10-23 14:05:00" など。この PC の時刻として読む)
  function whenOf(s) {
    const m = /(\d{4})[\/-](\d{1,2})[\/-](\d{1,2})[ T]+(\d{1,2}):(\d{2})(?::(\d{2}))?/.exec(String(s || ""));
    return m ? new Date(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +(m[6] || 0)).getTime() : null;
  }
  const pct = (s) => (s && s.total ? Math.round(100 * s.correct / s.total) : "");
  function flat(r) {
    const f = r.fields || {};
    return { row: r.row, listedSid: r.sidListed || "", name: r.name, submitted: r.when,
      serverScore: r.serverScore || "", serverCorrect: r.serverCorrect || "", status: r.status, sid: r.sid, account: r.account,
      course: f.course ? f.course.id : "", material: f.course ? f.course.hash.toString(16).padStart(4, "0") : "",
      correct: f.score ? f.score.correct : "", total: f.score ? f.score.total : "", points: pct(f.score),
      passed: f.score && f.score.pass != null ? (pct(f.score) >= f.score.pass ? 1 : 0) : "",
      tasksPassed: f.tasks ? f.tasks.filter((x) => x.passed).length : "", tasks: f.tasks ? f.tasks.length : "",
      tries: f.tasks ? f.tasks.map((x) => x.attempts).join("/") : "", minutes: f.duration != null ? f.duration : "",
      seen: f.seen ? f.seen.seen : "", slides: f.seen ? f.seen.total : "",
      time: f.time || "", studentName: f.name || "", certNo: r.certNo, notes: (r.notes || []).join(" ") };
  }
  function toCsv(rows) {
    const out = rows.map(flat);
    if (!out.length) return "";
    const keys = Object.keys(out[0]);
    const esc = (v) => { const s = String(v == null ? "" : v); return /[",\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s; };
    return "﻿" + [keys.join(","), ...out.map((o) => keys.map((k) => esc(o[k])).join(","))].join("\r\n") + "\r\n";
  }
  const api = { decode, parseText, readXlsx, submissions, openAll, toCsv, flat };
  root.ASLCertTool = api;
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  if (typeof document === "undefined" || !document.getElementById || !document.getElementById("makeKeys")) return;

  // ---------- 画面 ----------
  const en = !/^ja/i.test(navigator.language || "ja");
  const EN = { title: "Certificate keys and results", lead: "Opens AnimatedSlide certificate codes into a table of student IDs, scores and times. This page sends nothing to the network.",
    keysTitle: "1. Make the keys (once per course)", keysNote: "Put the public key (…_public.json) in AnimatedSlide's setting [Certificate public key]; it goes into the material. Only the teacher keeps the private key (…_private.json): never put it in materials, shared folders or mail. With a passphrase, the private key file alone cannot open codes.",
    keyName: "Key name", pass1: "Passphrase (optional)", pass2: "Passphrase (again)", makeKeys: "Make the keys", savePub: "Save the public key…", savePriv: "Save the private key…",
    saveNote: "After [Make the keys], choose where to save each key with the two buttons (Edge, Chrome; put the private key where only the teacher uses it). Browsers that cannot choose save into the downloads folder.",
    openTitle: "2. Open the codes", privKey: "Private key (…_private.json)", pass: "Passphrase", source: "Answers of the quiz (CSV or Excel: the answer status of the school system, the Forms answers of a Teams assignment, etc.)",
    pastePh: "You can also paste a table (one row per student, with the student ID and the ASL1-… code)", open: "Open", saveCsv: "Save CSV",
    checkNote: "\"Account\" compares the student ID in the code with the student ID column of the answers (the school system records who logged in; not checked when there is no such column). Repeated codes or student IDs are marked." };
  const L = {
    ja: { mismatch: "合言葉が 2 回で違います", saved: "保存しました: ", made: "鍵を作りました。公開鍵と秘密鍵を保存してください (秘密鍵を保存しないと、この鍵で作ったコードは開けません)",
          savedAll: "公開鍵と秘密鍵を保存しました", unsaved: "まだ保存していない鍵があります。このページを閉じると作った鍵は消えます", noKey: "秘密鍵のファイルを選んでください", noSubs: "コード (ASL1-…) が見つかりません",
          passphrase: "合言葉が違います", key: "この秘密鍵では開けません (別の科目の鍵)", tampered: "改ざん・打ち間違い", format: "コードの形ではない", ok: "OK",
          match: "一致", check: "要確認", sameCodeOthers: "同じコードを別の人も提出", sameCode: "同じコードを複数回", sameSid: "同じ在籍番号が複数", version: "資料の版が違う",
          shortTime: "学習の時間がほかの人よりずっと短い", timeAfter: "コードの日時が提出より後",
          summary: (n, ok, bad) => `${n} 件: 開けた ${ok} 件、開けない ${bad} 件`,
          head: ["行", "提出者 (在籍番号)", "名前", "提出", "小テストの点", "状態", "在籍番号", "アカウント", "点数 (コード)", "合否", "課題", "見た枚数", "日時", "番号", "注意"] },
    en: { mismatch: "The two passphrases differ", saved: "Saved: ", made: "The keys were made. Save the public and the private key (without the private key, codes made with this key cannot be opened)",
          savedAll: "The public and the private key were saved", unsaved: "A key is not saved yet. Closing this page loses the keys", noKey: "Choose the private key file", noSubs: "No code (ASL1-…) was found",
          passphrase: "Wrong passphrase", key: "This private key cannot open it (another course's key)", tampered: "Tampered or mistyped", format: "Not a code", ok: "OK",
          match: "match", check: "check", sameCodeOthers: "same code from another person", sameCode: "same code more than once", sameSid: "student ID repeated", version: "other version of the material",
          shortTime: "study time much shorter than others", timeAfter: "code made after the submission",
          summary: (n, ok, bad) => `${n} rows: ${ok} opened, ${bad} not`,
          head: ["Row", "Submitter (student ID)", "Name", "Submitted", "Quiz score", "Status", "Student ID", "Account", "Score (code)", "Pass", "Tasks", "Slides seen", "Date", "No.", "Notes"] }
  }[en ? "en" : "ja"];
  if (en) {
    document.documentElement.lang = "en";
    document.querySelectorAll("[data-t]").forEach((e) => { if (EN[e.dataset.t]) e.textContent = EN[e.dataset.t]; });
    document.querySelectorAll("[data-ph]").forEach((e) => { if (EN[e.dataset.ph]) e.placeholder = EN[e.dataset.ph]; });
    document.title = EN.title;
  }
  const $ = (id) => document.getElementById(id);
  function download(name, text, type) {
    const a = document.createElement("a"); a.href = URL.createObjectURL(new Blob([text], { type })); a.download = name;
    document.body.appendChild(a); a.click(); setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 1000);
  }
  // 保存先を選んで保存する (Edge・Chrome の showSaveFilePicker)。選べないブラウザではダウンロード。取り消したら false
  async function saveAs(name, text, type) {
    if (!window.showSaveFilePicker) { download(name, text, type); return name; }
    try {
      const ext = name.slice(name.lastIndexOf("."));
      const h = await window.showSaveFilePicker({ suggestedName: name, types: [{ description: ext, accept: { [type]: [ext] } }] });
      const w = await h.createWritable(); await w.write(new Blob([text], { type })); await w.close();
      return h.name;
    } catch (e) { if (e && e.name === "AbortError") return false; throw e; }
  }
  // 鍵は作った後、公開鍵・秘密鍵を別々のボタンで保存する (保存先を選ぶ窓はクリックからしか開けない。秘密鍵は別の場所に置けるように)
  let made = null;
  const keysMsg = (cls, text) => { const m = $("keysMsg"); m.className = cls; m.textContent = text; };
  $("makeKeys").addEventListener("click", async () => {
    const p1 = $("pass1").value, p2 = $("pass2").value;
    if (p1 !== p2) { keysMsg("err", L.mismatch); return; }
    const { pub, priv } = await Cert.makeKeys(p1 || undefined);
    const base = ($("keyName").value || "course").replace(/[^\w.-]/g, "_") + "-" + pub.kid;
    made = { pub: { name: base + "_public.json", text: JSON.stringify(pub, null, 1), saved: "" },
             priv: { name: base + "_private.json", text: JSON.stringify(priv, null, 1), saved: "" } };
    $("savePub").disabled = false; $("savePriv").disabled = false;
    keysMsg("note", L.made);
  });
  for (const [btn, k] of [["savePub", "pub"], ["savePriv", "priv"]]) {
    $(btn).addEventListener("click", async () => {
      if (!made) return;
      const name = await saveAs(made[k].name, made[k].text, "application/json");
      if (!name) return;
      made[k].saved = name;
      keysMsg("note", made.pub.saved && made.priv.saved ? L.savedAll + ": " + made.pub.saved + " / " + made.priv.saved : L.saved + name);
    });
  }
  window.addEventListener("beforeunload", (e) => { if (made && !(made.pub.saved && made.priv.saved)) { e.preventDefault(); e.returnValue = L.unsaved; } });
  let last = [];
  $("open").addEventListener("click", async () => {
    const out = $("summary"), tb = $("result"); tb.innerHTML = ""; out.className = "";
    const pf = $("privFile").files[0];
    if (!pf) { out.className = "err"; out.textContent = L.noKey; return; }
    const priv = JSON.parse(await pf.text());
    let rows = [];
    const sf = $("srcFile").files[0];
    if (sf) rows = /\.xlsx$/i.test(sf.name) ? await readXlsx(await sf.arrayBuffer()) : parseText(decode(await sf.arrayBuffer()));
    const subs = submissions(rows).concat(submissions(parseText($("paste").value)));      // 行の番号はそれぞれの表の行
    if (!subs.length) { out.className = "err"; out.textContent = L.noSubs; return; }
    const r = await openAll(subs, priv, $("pass").value);
    if (r.error) { out.className = "err"; out.textContent = L[r.error]; return; }
    last = r.rows;
    const ok = last.filter((x) => x.status === "ok").length;
    out.textContent = L.summary(last.length, ok, last.length - ok);
    const tr = document.createElement("tr"); L.head.forEach((h) => { const th = document.createElement("th"); th.textContent = h; tr.appendChild(th); }); tb.appendChild(tr);
    for (const x of last) {
      const f = flat(x), row = document.createElement("tr");
      const cells = [[f.row], [f.listedSid], [f.name], [f.submitted],
        [f.serverScore + (f.serverCorrect !== "" ? (f.serverScore !== "" ? " (" : "") + f.serverCorrect + (f.serverScore !== "" ? ")" : "") : "")], [L[f.status] || f.status, f.status === "ok" ? "ok" : "ng"], [f.sid],
        [f.account ? L[f.account] : "", f.account === "match" ? "ok" : (f.account ? "warn" : "")], [f.points === "" ? "" : f.points + " (" + f.correct + "/" + f.total + ")"],
        [f.passed === "" ? "" : (f.passed ? "○" : "×"), f.passed === 1 ? "ok" : (f.passed === 0 ? "ng" : "")], [f.tasks === "" ? "" : f.tasksPassed + "/" + f.tasks],
        [f.slides === "" ? "" : f.seen + "/" + f.slides, f.slides !== "" && f.seen < f.slides ? "warn" : ""],
        [f.time ? new Date(f.time).toLocaleString() : ""], [f.certNo], [(x.notes || []).map((n) => L[n]).join("、"), x.notes && x.notes.length ? "warn" : ""]];
      for (const [v, cls] of cells) { const td = document.createElement("td"); td.textContent = v == null ? "" : String(v); if (cls) td.className = cls; row.appendChild(td); }
      tb.appendChild(row);
    }
    $("saveCsv").disabled = false;
  });
  $("saveCsv").addEventListener("click", () => saveAs("certificates.csv", toCsv(last), "text/csv"));
})(typeof window !== "undefined" ? window : globalThis);
