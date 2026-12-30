// Code 128 (set B), so the label on a package can really be scanned.
const W = "212222222122222221121223121322131222122213122312132212221213221312231212112232122132122231113222123122123221223211221132221231213212223112312131311222321122321221312212322112322211212123212321232121111323131123131321112313132113132311211313231113231311112133112331132131113123113321133121313121211331231131213113213311213131311123311321331121312113312311332111314111221411431111111224111422121124121421141122141221112214112412122114122411142112142211241211221114413111241112134111111242121142121241114212124112124211411212421112421211212141214121412121111143111341131141114113114311411113411311113141114131311141411131211412211214211232";
const patterns = W.match(/.{6}/g), STOP = "2331112";

export function barcode(text) {
  const codes = [104, ...[...text].map((c) => c.charCodeAt(0) - 32)];
  codes.push(codes.reduce((sum, c, i) => sum + c * (i || 1), 0) % 103);
  const bars = codes.map((c) => patterns[c]).join("") + STOP, svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  let x = 10, d = "";
  [...bars].forEach((n, i) => { if (i % 2 === 0) d += `M${x} 0h${n}v1h-${n}z`; x += +n; });
  const path = document.createElementNS("http://www.w3.org/2000/svg", "path"); path.setAttribute("d", d); path.setAttribute("fill", "#2b0509");
  svg.setAttribute("viewBox", `0 0 ${x + 10} 1`); svg.setAttribute("preserveAspectRatio", "none"); svg.setAttribute("shape-rendering", "crispEdges");
  svg.setAttribute("role", "img"); svg.setAttribute("aria-label", `Barcode of commit ${text}`); svg.append(path);
  return svg;
}
