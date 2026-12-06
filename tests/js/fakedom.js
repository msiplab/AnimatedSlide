/* テスト用の小さな DOM (node で plugins/<id>/page.js を読むため)。要る分だけ: 要素の木・class・属性・イベント・
   querySelector(All) の ".class" / "#id" / "tag"、textContent、innerHTML = "" で空にする。ブラウザの代わりではない。 */
"use strict";
class ClassList {
  constructor(el) { this.el = el; this.set = new Set(); }
  add(...c) { c.forEach((x) => this.set.add(x)); }
  remove(...c) { c.forEach((x) => this.set.delete(x)); }
  contains(c) { return this.set.has(c); }
  toggle(c, on) { if (on === undefined) on = !this.set.has(c); if (on) this.set.add(c); else this.set.delete(c); return on; }
}
class El {
  constructor(tag) {
    this.tagName = String(tag).toUpperCase(); this.children = []; this.parentNode = null; this.style = {}; this.dataset = {};
    this.attrs = {}; this.listeners = {}; this._text = ""; this.classList = new ClassList(this); this.disabled = false; this.value = "";
  }
  get className() { return [...this.classList.set].join(" "); }
  set className(v) { this.classList.set = new Set(String(v).split(/\s+/).filter(Boolean)); }
  get id() { return this.attrs.id || ""; }
  set id(v) { this.attrs.id = v; }
  appendChild(c) { if (c.parentNode) c.parentNode.removeChild(c); c.parentNode = this; this.children.push(c); return c; }
  insertBefore(c, ref) { if (!ref) return this.appendChild(c); if (c.parentNode) c.parentNode.removeChild(c); c.parentNode = this; this.children.splice(this.children.indexOf(ref), 0, c); return c; }
  removeChild(c) { this.children = this.children.filter((x) => x !== c); c.parentNode = null; return c; }
  remove() { if (this.parentNode) this.parentNode.removeChild(this); }
  get isConnected() { let p = this; while (p.parentNode) p = p.parentNode; return p.tagName === "BODY"; }   // body の下にあるか
  get firstChild() { return this.children[0] || null; }
  get nextSibling() { const p = this.parentNode; if (!p) return null; return p.children[p.children.indexOf(this) + 1] || null; }
  get lastChild() { return this.children[this.children.length - 1] || null; }
  get textContent() { return this._text + this.children.map((c) => c.textContent).join(""); }
  set textContent(v) { this.children = []; this._text = String(v); }
  set innerHTML(v) {           // "" で空、<span> だけの簡単な形を子にする (クイズの番号の欄)
    this.children = []; this._text = "";
    const re = /<(\w+)(?:\s+class="([^"]*)")?>([^<]*)<\/\1>/g; let m;
    while ((m = re.exec(String(v)))) { const e = new El(m[1]); if (m[2]) e.className = m[2]; e._text = m[3]; this.appendChild(e); }
  }
  get innerHTML() { return this.textContent; }
  setAttribute(k, v) { this.attrs[k] = String(v); }
  getAttribute(k) { return k in this.attrs ? this.attrs[k] : null; }
  removeAttribute(k) { delete this.attrs[k]; }
  addEventListener(n, f) { (this.listeners[n] = this.listeners[n] || []).push(f); }
  dispatch(n, e) { e = Object.assign({ stopPropagation() {}, preventDefault() {}, target: this }, e || {}); (this.listeners[n] || []).forEach((f) => f(e)); }
  click() { if (!this.disabled) this.dispatch("click"); }
  focus() {} select() {} blur() {}
  matches(sel) {
    if (sel.startsWith(".")) return sel.slice(1).split(".").every((c) => this.classList.contains(c));
    if (sel.startsWith("#")) return this.id === sel.slice(1);
    return this.tagName === sel.toUpperCase();
  }
  all() { return this.children.flatMap((c) => [c, ...c.all()]); }
  querySelectorAll(sel) { const parts = sel.trim().split(/\s+/); const last = parts.pop(); return this.all().filter((e) => e.matches(last)); }
  querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
}
function install() {
  const body = new El("body");
  const document = {
    body, documentElement: Object.assign(new El("html"), { lang: "ja" }),
    createElement: (t) => new El(t),
    getElementById: (id) => (body.id === id ? body : body.all().find((e) => e.id === id) || null),
    addEventListener() {}, querySelector: (s) => body.querySelector(s), querySelectorAll: (s) => body.querySelectorAll(s)
  };
  global.document = document;
  global.window = global;
  global.requestAnimationFrame = (f) => setTimeout(f, 0);
  if (!global.performance) global.performance = { now: () => Date.now() };
  const stage = new El("div"); stage.id = "stage"; body.appendChild(stage);
  const sub = new El("div"); sub.id = "subtitle"; stage.appendChild(sub);
  return { document, body, stage, El };
}
module.exports = { install, El };
