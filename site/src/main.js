import { createScene } from "./scene.js";
import { readRegistry, describe, HOLD } from "./registry.js";
import { barcode } from "./barcode.js";

const $ = (s, root = document) => root.querySelector(s), $$ = (s, root = document) => [...root.querySelectorAll(s)];
const el = (tag, props = {}, ...kids) => { const e = Object.assign(document.createElement(tag), props); e.append(...kids); return e; };
const still = matchMedia("(prefers-reduced-motion: reduce)").matches;

// Permissions, each tied to a place on the protein. The package in the picture has just added Net.
const CAPS = [["Clock", 60], ["Db", 120], ["Env", 20], ["Ffi", 170], ["Fs", 215], ["Net", 300], ["Process", 262], ["Random", 350], ["Scheduler", 420], ["Stdio", 480], ["Tty", 540]];
const tags = $("#tags"), leads = $("#leads"), svg = (t) => document.createElementNS("http://www.w3.org/2000/svg", t);
const marks = CAPS.map(([name, residue]) => {
  const cls = name === "Net" ? "new" : "", tag = el("span", { textContent: name === "Net" ? "Net, new" : name, className: cls });
  const line = svg("line"), dot = svg("circle"); dot.setAttribute("r", 4); for (const n of [line, dot]) { n.setAttribute("class", cls); leads.append(n); }
  tags.append(tag); $(".caps").append(el("li", { textContent: tag.textContent, className: cls }));
  return { residue, tag, line, dot };
});
tags.style.opacity = leads.style.opacity = 0;
let shown = 0;
function onTags(k, at) {
  if (k < 0.004 && shown < 0.004) return;
  shown = k; tags.style.opacity = leads.style.opacity = Math.max(0, k * 1.6 - 0.6);
  if (k < 0.3) return;
  const w = leads.clientWidth, h = leads.clientHeight, cx = w * 0.7, reach = Math.min(w * 0.215, h * 0.42);
  const pts = marks.map((m) => ({ m, p: at(m.residue) })).sort((a, b) => a.p[0] - b.p[0]);
  // Six on the left, the rest on the right, each side ordered by height so no lines cross.
  [pts.slice(0, 5), pts.slice(5)].forEach((side, s) => side.sort((a, b) => a.p[1] - b.p[1]).forEach(({ m, p }, i) => {
    const y = h * (0.17 + (0.6 * (i + 0.5)) / side.length), x = cx + (s ? 1 : -1) * reach;
    m.tag.style.transform = `translate(${x}px, ${y}px) translate(${s ? "0" : "-100%"}, -50%)`;
    for (const [k2, v] of Object.entries({ x1: x, y1: y, x2: p[0], y2: p[1] })) m.line.setAttribute(k2, v);
    m.dot.setAttribute("cx", p[0]); m.dot.setAttribute("cy", p[1]);
  }));
}

let scene = null;
try { scene = createScene($("#scene"), { still, onTags }); } catch (e) { console.warn("No 3D picture:", e.message); $("#scene").remove(); }

const texts = $$(".txt"), chapters = $$(".ch"), steps = $$(".steps li"), bar = $(".bar");
function onScroll() {
  let p = 0;
  for (const [i, c] of chapters.entries()) { const r = c.getBoundingClientRect(); if (r.top <= 0) p = i + Math.min(1, -r.top / r.height); }
  if (scene) scene.progress = p;
  if (scene && scrollY > innerHeight * 0.5) scene.skipIntro();
  // Text fades before it crosses the red cells or the header.
  for (const t of texts) { const y = t.getBoundingClientRect().top / innerHeight; t.style.opacity = y > 0 ? Math.max(0, 1 - y * 2.6) : Math.max(0, 1 + y * 3.2); }
  const at = Math.min(5, Math.floor(p + 0.35));
  steps.forEach((s, i) => { s.classList.toggle("on", i === at); s.style.setProperty("--f", Math.min(1, Math.max(0, p + 0.35 - i))); });
  const under = document.elementsFromPoint(innerWidth / 2, 70).map((e) => e.closest(".registry, .list, .limits, footer")).find(Boolean);
  bar.classList.toggle("dark", under ? under.matches(".registry, footer") : p > 5.62); bar.classList.toggle("light", !!under?.matches(".list, .limits"));
}
addEventListener("scroll", onScroll, { passive: true }); addEventListener("resize", onScroll); onScroll();

// Live registry
const live = (name) => $(`[data-live="${name}"]`);
const hms = (s) => [s / 3600, (s / 60) % 60, s % 60].map((v) => String(Math.floor(v)).padStart(2, "0")).join(":");
function label(p) {
  const r = p.releases.at(-1), [owner] = p.repo.split("/"), state = describe(p);
  const cell = (cls, ...kids) => el("div", { className: cls }, ...kids), small = (t) => el("small", { textContent: t });
  const title = el("h3", {}, el("a", { href: `https://github.com/${p.repo}`, textContent: p.name }));
  if (!r) return el("article", { className: "bag" }, cell("full", title, small(`by ${owner}. No version pinned yet.`)));
  const proof = r.evidence.at(-1), pass = proof && el("a", { textContent: `${proof.verdict === "Pass" ? "Passed" : "Failed"} on Blood ${proof.toolchain}` });
  if (pass && proof.url.startsWith("https://github.com/")) pass.href = proof.url;
  const bag = el("article", { className: "bag" },
    cell("", title, small(`by ${owner}`)), cell("", small("Version"), el("div", { className: "ver", textContent: r.version })),
    cell("", barcode(r.commit.slice(0, 12)), el("code", { textContent: r.commit })), cell("", small("Permissions"), el("strong", { textContent: r.permissions.join(", ") || "None" })),
    cell("", small("Crossmatch"), el("strong", {}, pass ?? "Not run yet")), cell(`state ${state.kind}`, small("Status"), el("strong", { textContent: state.text })));
  if (r.listing) bag.append(cell("full", small("Install"), el("code", { textContent: `blood pkg add github:${p.repo}@${r.commit} --name=${p.name}` })));
  return bag;
}
function show(packages) {
  const space = el("a", { className: "space", href: "#list" }, el("strong", { textContent: "This space is for yours" }), el("span", { textContent: "List a package" }));
  $("#labels").replaceChildren(...packages.map(label), space);
  const p = packages.find((x) => x.releases.some((r) => r.evidence.length)); if (!p) return;
  const r = p.releases.at(-1), proof = r.evidence.at(-1);
  live("commit").textContent = `${p.repo} v${r.version}\n${r.commit}`;
  if (proof) live("evidence").textContent = `${p.name} ${r.version} on Blood ${proof.toolchain}: ${proof.verdict.toLowerCase()}`;
  const tick = () => {
    const left = r.pinned_at + HOLD - Date.now() / 1000, clock = live("clock");
    if (scene) scene.held = left > 0 ? 72 - left / 3600 : 72;
    if (left > 0) { clock.replaceChildren(el("b", { textContent: hms(left) }), `until ${p.name} ${r.version} can be listed`); setTimeout(tick, 1000); }
    else clock.replaceChildren(el("b", { textContent: "72:00:00" }), `served by ${p.name} ${r.version}`);
  };
  tick();
}
readRegistry().then((all) => all.length ? show(all) : $("#labels").replaceChildren(el("p", { className: "note", textContent: "No packages yet. Yours could be the first." })))
  .catch(() => $("#labels").replaceChildren(el("p", { className: "note" }, "GitHub did not answer. The same list is in ", el("a", { href: "https://github.com/copyleftdev/albumin/blob/main/PACKAGES.md", textContent: "PACKAGES.md" }), ".")));

for (const pre of $$(".how pre")) {
  const text = pre.textContent, b = el("button", { className: "copy", type: "button", textContent: "Copy" });
  b.onclick = async () => { try { await navigator.clipboard.writeText(text); b.textContent = "Copied"; } catch { b.textContent = "Press Ctrl+C"; getSelection().selectAllChildren(pre.firstChild); } setTimeout(() => (b.textContent = "Copy"), 1600); };
  pre.append(b);
}
if (!still) {
  const seen = new IntersectionObserver((es) => es.forEach((e) => {
    if (!e.isIntersecting) return; seen.unobserve(e.target);
    const to = +e.target.dataset.n, t0 = performance.now(), step = (t) => { const k = Math.min(1, (t - t0) / 1100); e.target.textContent = Math.round(to * (1 - (1 - k) ** 4)).toLocaleString("en-US"); if (k < 1) requestAnimationFrame(step); };
    requestAnimationFrame(step);
  }), { threshold: 0.6 });
  $$("[data-n]").forEach((n) => seen.observe(n));
}
if (location.hash === "#debug") window.albumin = scene;
