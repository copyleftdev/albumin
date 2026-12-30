// Reads the index straight from GitHub. Everything in it was written by strangers, so it is only ever shown as text.
const REPO = "copyleftdev/albumin", KEY = "albumin-index";
export const HOLD = 72 * 3600;

export async function readRegistry() {
  try { const c = JSON.parse(sessionStorage.getItem(KEY)); if (c && Date.now() - c.at < 300_000) return c.all; } catch { /* no usable copy */ }
  const get = async (url) => { const r = await fetch(url); if (!r.ok) throw new Error(`${r.status} ${url}`); return r.json(); };
  const { tree } = await get(`https://api.github.com/repos/${REPO}/git/trees/main?recursive=1`);
  const paths = tree.map((f) => f.path).filter((p) => /^index\/[^/]+\/[^/]+\.json$/.test(p));
  const all = (await Promise.all(paths.map((p) => get(`https://raw.githubusercontent.com/${REPO}/main/${p.split("/").map(encodeURIComponent).join("/")}`)))).filter((p) => !p.opted_out || p.releases.some((r) => r.listing));
  all.sort((a, b) => (b.releases.at(-1)?.pinned_at ?? 0) - (a.releases.at(-1)?.pinned_at ?? 0));
  try { sessionStorage.setItem(KEY, JSON.stringify({ at: Date.now(), all })); } catch { /* storage is off */ }
  return all;
}

/** The newest release's status in words. The rules are in src/core.blood; this only describes them. */
export function describe(p) {
  const r = p.releases.at(-1), proof = r?.evidence.at(-1);
  if (!r) return { text: "No version yet", kind: "" };
  if (r.yanked) return { text: "Yanked", kind: "bad" };
  if (r.listing) return { text: "Listed", kind: "ok" };
  if (!proof) return { text: "Waiting for its crossmatch", kind: "" };
  if (proof.verdict !== "Pass") return { text: "Failed its tests", kind: "bad" };
  const base = p.releases.slice(0, -1).filter((x) => x.listing && !x.yanked).at(-1)?.permissions ?? [];
  if (!r.approved.includes(r.commit) && r.permissions.some((x) => !base.includes(x))) return { text: "Waiting for review", kind: "" };
  const left = (r.pinned_at + HOLD - Date.now() / 1000) / 3600;
  return left > 0 ? { text: left < 1 ? "On hold, under 1 h left" : `On hold, ${Math.floor(left)} h left`, kind: "" } : { text: "Ready for the next run", kind: "" };
}
