/* AnimatedSlide PWA service worker: アプリの殻 (ページ・スクリプト・アイコン) をキャッシュしてオフラインでも開けるようにする。
   版 (0.46.1__2026-12-05_-202612052203) が変わると殻のキャッシュを入れ替える。
   ?open= で取り寄せた .aslpres (同じサーバーのもの) は別のキャッシュ (TALKS。版を上げても消さない) に取っておき、
   オフラインのときはそれを返す。オンラインのときは毎回取り寄せる (資料の更新が見えるように)。
   展開した中身は blob: なのでここは通らない。                                                            */
const CACHE = "asl-pwa-0.46.1__2026-12-05_-202612052203";
const TALKS = "asl-pwa-talks";
// ページの JS / CSS ("./viewer.css", "./plugins/scene/page.css", "./plugins/live/page.css", "./plugins/quiz/page.css", "./plugins/course/page.css", "./viewer.js", "./asl-char.js", "./asl-narr.js", "./plugins/scene/page.js", "./plugins/cast/page.js", "./plugins/chart/page.js", "./plugins/live/page.js", "./plugins/quiz/page.js", "./plugins/course/cert.js", "./plugins/course/page.js", "./asl-input.js") は tools/buildPwa が asl.webScripts の並び (組み込みのプラグインも) から書く
const SHELL = ["./", "./index.html", "./viewer.css", "./plugins/scene/page.css", "./plugins/live/page.css", "./plugins/quiz/page.css", "./plugins/course/page.css", "./viewer.js", "./asl-char.js", "./asl-narr.js", "./plugins/scene/page.js", "./plugins/cast/page.js", "./plugins/chart/page.js", "./plugins/live/page.js", "./plugins/quiz/page.js", "./plugins/course/cert.js", "./plugins/course/page.js", "./asl-input.js",
               "./pwa.js", "./pwa.css", "./manifest.webmanifest", "./icon-192.png", "./icon-512.png"];
self.addEventListener("install", (e) => {
  // ブラウザの HTTP キャッシュ (GitHub Pages は 10 分) の古い写しを入れないよう、サーバーから取り直す
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(SHELL.map((u) => new Request(u, { cache: "reload" })))).then(() => self.skipWaiting()));
});
self.addEventListener("activate", (e) => {
  e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => k !== CACHE && k !== TALKS).map((k) => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener("fetch", (e) => {
  const u = new URL(e.request.url);
  if (u.origin !== location.origin || e.request.method !== "GET") return;
  if (u.pathname.toLowerCase().endsWith(".aslpres")) {          // 資料: ネットが先、だめなら取っておいたもの
    const key = u.origin + u.pathname;
    e.respondWith(fetch(e.request).then((res) => {
      if (res.ok) { const cp = res.clone(); caches.open(TALKS).then((c) => c.put(key, cp)); }
      return res;
    }).catch((err) => caches.open(TALKS).then((c) => c.match(key)).then((hit) => hit || Promise.reject(err))));
    return;
  }
  e.respondWith(caches.match(e.request, { ignoreSearch: true }).then((hit) => hit || fetch(e.request).then((res) => {
    if (res.ok && SHELL.some((s) => u.pathname.endsWith(s.slice(1)))) { const cp = res.clone(); caches.open(CACHE).then((c) => c.put(e.request, cp)); }
    return res;
  })));
});
