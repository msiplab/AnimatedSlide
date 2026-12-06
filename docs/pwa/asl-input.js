/* Keyboard handling for the AnimatedSlide viewer. All keys are handled here (when the uihtml page has
   focus, MATLAB's KeyPressFcn does not fire) and forwarded to MATLAB as "key" events via ASL.send.  */
(function () {
  "use strict";
  const ASL = window.ASL;
  function handled(e, key) {
    e.preventDefault(); e.stopPropagation();
    ASL.send("hotkey", { key: key, slide: ASL.state.slide, step: ASL.state.step });
  }
  const MODS = ["Shift", "Control", "Alt", "Meta", "AltGraph", "CapsLock", "Fn", "OS"];
  function inField(t) { return !!(t && t.closest && t.closest("input, textarea, select, [contenteditable]")); }
  function openShown() { const o = document.getElementById("open"); return !!(o && !o.classList.contains("hide")); }
  window.addEventListener("keydown", (e) => {
    // 録画の間は、どのキーもページの操作にしない (前は打ったキーが送り・戻りになった)。Esc だけ「録画を止める」を MATLAB に
    if (ASL.state.recording) { e.preventDefault(); e.stopPropagation(); if (e.key === "Escape") ASL.send("recordStop", {}); return; }
    if (inField(e.target)) return;                                   // 文字の入力欄 (PWA の URL 欄) にはキーを渡す
    if (openShown()) return;                                         // PWA の「開く画面」が出ている間は、ページの操作にしない (Escape は pwa.js が閉じる)
    if (MODS.includes(e.key)) return;                                // Shift だけ・Alt だけ (Alt+Tab) では始めない
    if ((e.ctrlKey || e.metaKey || e.altKey) && e.key !== "Escape") return;   // Ctrl+P・Ctrl+C などはブラウザに任せる
    if (/^F\d{1,2}$/.test(e.key)) return;                             // F5・F11 などもブラウザに
    if (e.repeat && !["ArrowRight", "ArrowLeft", " ", "PageDown", "PageUp"].includes(e.key)) return;
    if (e.key === "?" || e.key === "h" || e.key === "H") { if (ASL.toggleHelp) ASL.toggleHelp(); return handled(e, "help"); }
    if (ASL.helpOpen && ASL.helpOpen()) { ASL.toggleHelp(false); return handled(e, "helpClose"); }   // 一覧が開いているときのキーは閉じるだけ
    if (ASL.overviewOpen && ASL.overviewOpen()) { ASL.overviewKey(e); return handled(e, "overview"); }   // スライドの一覧が開いている間は、選ぶ・飛ぶ・閉じるだけ (0.46.0)
    if (!ASL.state.started && e.key !== "Escape") { ASL.start(); return handled(e, "start"); }   // 最初のキーは「始める」だけ (送らない)
    if (ASL.plugins && ASL.plugins.key(e)) return handled(e, "plugin");                           // プラグインのキー (背景の G など)
    switch (e.key) {
      case "ArrowRight": case "PageDown": case " ": case "Enter":
        if (ASL.navLocked && ASL.navLocked()) return handled(e, "locked");
        if (e.shiftKey) ASL.nextSlide(); else ASL.next(); return handled(e, "next");
      case "ArrowLeft": case "PageUp": case "Backspace":
        if (e.shiftKey) ASL.prevSlide(); else ASL.prev(); return handled(e, "prev");
      case "ArrowDown": if (ASL.navLocked && ASL.navLocked()) return handled(e, "locked"); ASL.nextSlide(); return handled(e, "nextSlide");
      case "ArrowUp": ASL.prevSlide(); return handled(e, "prevSlide");
      case "Home": ASL.first(); return handled(e, "first");
      case "End": {                                                  // 最後へ: クイズの止め・分岐も聞く (次へ進むのと同じ)
        if (ASL.navLocked && ASL.navLocked()) return handled(e, "locked");
        const r = ASL.plugins && ASL.plugins.beforeNext ? ASL.plugins.beforeNext(true) : null;
        if (r === "block" || (r && r.stay)) return handled(e, "locked");
        ASL.last(); return handled(e, "last");
      }
      case "f": case "F": if (!ASL.state.html && ASL.toggleFullscreen) ASL.toggleFullscreen(); return handled(e, "fullscreen");   // MATLAB が無いとき (PWA・ブラウザ) はページで全画面に
      case "Escape": if (!ASL.state.html && document.fullscreenElement) { document.exitFullscreen(); } return handled(e, "escape");
      case "b": case "B": case ".": ASL.toggleBlack(); return handled(e, "black");
      case "c": case "C": if (ASL.toggleChars) ASL.toggleChars(); return handled(e, "chars");
      case "p": case "P": ASL.hidePointer(); return handled(e, "pointerOff");
      case "l": case "L": if (ASL.setLogo) ASL.setLogo(!document.getElementById("logo").classList.contains("on")); return handled(e, "logo");
      case "s": case "S": if (ASL.toggleSubtitle) ASL.toggleSubtitle(); return handled(e, "subtitle");
      case "a": case "A": if (ASL.cycleSubLang) ASL.cycleSubLang(); return handled(e, "subLang");   // 字幕の言語 (日本語と英語の両方があるとき。0.43.0)
      case "n": case "N": if (ASL.toggleNarration) ASL.toggleNarration(); return handled(e, "narration");
      case "k": case "K": if (ASL.togglePause) ASL.togglePause(); return handled(e, "pause");   // 一時停止・続ける (0.42.0)
      case "<": if (ASL.stepRate) ASL.stepRate(-1); return handled(e, "rateDown");               // 再生の速度 (0.44.0。VoicedSlide の HTML と同じキー。「.」は暗転なので「,」「.」は使わない)
      case ">": if (ASL.stepRate) ASL.stepRate(+1); return handled(e, "rateUp");
      case "r": case "R": if (ASL.toggleLoop) ASL.toggleLoop(); return handled(e, "loop");   // リピート再生 (0.45.0。L はロゴなので R)
      case "t": case "T": if (ASL.toggleOverview) ASL.toggleOverview(); return handled(e, "overview");   // スライドの一覧 (設定で on の資料だけ。0.46.0)
      case "m": case "M": if (ASL.toggleBuddyVoice) ASL.toggleBuddyVoice(); return handled(e, "buddyVoice");   // サブの声の on / off (0.24.0。N はメインの読み上げ)
      case "[": if (ASL.chartParam) ASL.chartParam(-1); return handled(e, "paramDown");
      case "]": if (ASL.chartParam) ASL.chartParam(+1); return handled(e, "paramUp");
      case "1": case "2": case "3": case "4": case "5":             // 表情の確認 (開発用。?debug か window.ASL_DEBUG のときだけ。発表中に数字で表情が変わらないように)
        if (window.ASL_DEBUG && ASL.debugExpr) { ASL.debugExpr(+e.key); return handled(e, "expr" + e.key); }
        return;
      default: return;
    }
  }, true);
  // Keep keyboard focus on the page so keys arrive even after clicking the slide
  function grab() { try { if (inField(document.activeElement)) return; window.focus(); document.body.focus(); } catch (e) { /* ignore */ } }
  document.addEventListener("DOMContentLoaded", () => { document.body.tabIndex = 0; grab(); setTimeout(grab, 300); setTimeout(grab, 1500); });
  window.addEventListener("focus", grab);
  document.addEventListener("mouseenter", grab);
  document.addEventListener("mouseup", grab);
})();
