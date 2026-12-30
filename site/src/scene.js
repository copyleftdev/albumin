// The moving picture: human serum albumin, drawn from its two measured crystal structures.
// 1AO6 is the empty protein and 1E7I is the same protein carrying seven fatty acids.
import * as THREE from "three";
import data from "./albumin.json";

const INK = new THREE.Color("#2b0509"), RED = new THREE.Color("#d4112f"), DEEP = new THREE.Color("#5a0716");
const PALE = new THREE.Color("#f9df83"), PLASMA = new THREE.Color("#f0c23c"), AMBER = new THREE.Color("#dd9a1f");
const N = data.a.length / 3, PER = 6, RINGS = (N - 1) * PER + 1;
const FIRST = data.first, DOM = [196 - FIRST, 383 - FIRST]; // last residue of domains I and II

const smooth = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
const mix = (a, b, t) => a + (b - a) * t;

/** Points, width directions and tangents along the chain, one row of texels each. */
function frames() {
  const point = (src, i) => new THREE.Vector3(src[3 * i] / 10, src[3 * i + 1] / 10, src[3 * i + 2] / 10);
  const build = (src, like) => {
    const p = Array.from({ length: N }, (_, i) => point(src, i));
    // The ribbon of a helix lies along the helix axis, which the turn of the chain gives.
    const w = p.map((_, i) => {
      const a = p[Math.max(0, i - 1)], b = p[Math.min(N - 1, Math.max(1, i))], c = p[Math.min(N - 1, i + 1)];
      const v = b.clone().sub(a).cross(c.clone().sub(b));
      return v.lengthSq() < 1e-4 ? new THREE.Vector3(0, 1, 0) : v.normalize();
    });
    for (let i = 1; i < N; i++) if (data.h[i] === "0" && w[i].dot(w[i - 1]) < 0) w[i].negate();
    const ws = w.map((v, i) => v.clone().add(w[Math.max(0, i - 1)]).add(w[Math.min(N - 1, i + 1)]).normalize());
    if (like) ws.forEach((v, i) => { if (v.dot(like[i]) < 0) v.negate(); });
    const curve = new THREE.CatmullRomCurve3(p, false, "centripetal");
    const c = [], d = [], t = [];
    for (let r = 0; r < RINGS; r++) {
      const u = r / (RINGS - 1), f = r / PER, i = Math.min(N - 2, Math.floor(f));
      c.push(curve.getPoint(u)); t.push(curve.getTangent(u));
      d.push(ws[i].clone().lerp(ws[i + 1], f - i).normalize());
    }
    return { c, d, t, ws };
  };
  const A = build(data.a), B = build(data.b, A.ws);
  const px = new Float32Array(RINGS * 6 * 4);
  const put = (row, r, v, w) => px.set([v.x, v.y, v.z, w], (row * RINGS + r) * 4);
  for (let r = 0; r < RINGS; r++) {
    const f = r / PER, i = Math.min(N - 2, Math.floor(f));
    const h = mix(+data.h[i], +data.h[i + 1], smooth(0, 1, f - i));
    put(0, r, A.c[r], h); put(1, r, A.d[r], 0); put(2, r, A.t[r], 0);
    put(3, r, B.c[r], h); put(4, r, B.d[r], 0); put(5, r, B.t[r], 0);
  }
  const tex = new THREE.DataTexture(px, RINGS, 6, THREE.RGBAFormat, THREE.FloatType);
  tex.needsUpdate = true;
  return { tex, B: B.c };
}

/** A tube whose vertices are only (ring, angle). The shader places them. */
function tube(step, sides) {
  const pos = [], idx = [], rings = [];
  for (let r = 0; r < RINGS; r += step) rings.push(r);
  rings.forEach((r) => { for (let k = 0; k < sides; k++) pos.push(r, (k / sides) * Math.PI * 2, 0); });
  for (let r = 0; r < rings.length - 1; r++) for (let k = 0; k < sides; k++) {
    const a = r * sides + k, b = r * sides + ((k + 1) % sides), c = a + sides, d = b + sides;
    idx.push(a, b, c, b, d, c);
  }
  return { pos: new THREE.Float32BufferAttribute(pos, 3), idx };
}

const SHARED = /* glsl */ `
  uniform float uTime, uPhase, uOut, uSplit, uHorizon, uRise;
  uniform vec2 uPointer;
  varying vec3 vN; varying float vDepth; varying vec3 vTint; varying float vGlow;
  const vec3 D1 = vec3(-20., 7., 5.), D2 = vec3(2., -7., -4.), D3 = vec3(21., 6., 2.);
  vec3 domainShift(float s) {
    float a = smoothstep(${(DOM[0] / N - 0.012).toFixed(4)}, ${(DOM[0] / N + 0.012).toFixed(4)}, s);
    float b = smoothstep(${(DOM[1] / N - 0.012).toFixed(4)}, ${(DOM[1] / N + 0.012).toFixed(4)}, s);
    return mix(mix(D1, D2, a), D3, b) * uSplit;
  }
  mat3 turn(vec3 k, float a) {
    k = normalize(k); float c = cos(a), s = sin(a), t = 1. - c;
    return mat3(t*k.x*k.x+c, t*k.x*k.y+s*k.z, t*k.x*k.z-s*k.y, t*k.x*k.y-s*k.z, t*k.y*k.y+c, t*k.y*k.z+s*k.x, t*k.x*k.z+s*k.y, t*k.y*k.z-s*k.x, t*k.z*k.z+c);
  }
  void place(vec4 world, vec3 n) {
    vec4 mv = viewMatrix * world; vDepth = -mv.z;
    vN = normalize(mat3(viewMatrix) * n); gl_Position = projectionMatrix * mv;
  }`;

const RIBBON = /* glsl */ `
  uniform sampler2D uTex; uniform float uFold, uLoad, uScan, uScanOn, uTag;
  #ifdef CROWD
  attribute vec4 aSeed; attribute vec4 aSeed2; uniform float uCrowd;
  #endif
  ${SHARED}
  vec4 row(int y) { return texelFetch(uTex, ivec2(int(position.x), y), 0); }
  vec3 loose(float s) {
    float a = s * 13.;
    return vec3((s - .5) * 360., sin(a + uTime * .5) * 24. + sin(s * 37. - uTime * .9) * 5., cos(a * .8 + uTime * .4) * 42.);
  }
  void main() {
    float s = position.x / ${(RINGS - 1).toFixed(1)};
    vec4 ca = row(0); float h = ca.w;
    vec3 c = mix(ca.xyz, row(3).xyz, uLoad);
    vec3 w = normalize(mix(row(1).xyz, row(4).xyz, uLoad));
    vec3 t = normalize(mix(row(2).xyz, row(5).xyz, uLoad));
    float deep = smoothstep(4., 34., length(c));
    float f = 1.;
    #ifndef CROWD
    // Folding starts in the middle of the chain and runs to both ends.
    f = smoothstep(0., 1., uFold * 2. - abs(s - .5) * 2.);
    if (f < 1.) {
      vec3 u = loose(s), ut = normalize(loose(s + .002) - loose(s - .002));
      mat3 R = turn(vec3(.2, 1., .1), (1. - f) * 2.4);
      c = R * mix(u, c, f); t = normalize(R * (mix(ut, t, f) + 1e-4)); w = normalize(R * mix(vec3(.1, 1., .2), w, f));
      deep = mix(1., deep, f);
    }
    c += domainShift(s);
    c += normalize(c + .01) * sin(uTime * .9 + s * 9.) * .5;
    #endif
    w = normalize(w - t * dot(w, t)); vec3 b = cross(t, w);
    float hf = h * f, wide = mix(.62, 1.9, hf), thin = mix(.62, .5, hf);
    float cs = cos(position.y), sn = sin(position.y);
    vec3 n = normalize(w * cs / wide + b * sn / thin);
    vec3 p = c + w * cs * (wide + uOut) + b * sn * (thin + uOut);
    float d = s * ${N.toFixed(1)};
    vTint = d < ${DOM[0].toFixed(1)} ? vec3(1., .965, .84) : d < ${DOM[1].toFixed(1)} ? vec3(1., .83, .42) : vec3(.93, .53, .13);
    vTint *= mix(.62, 1., deep);
    vGlow = 0.;
    #ifdef CROWD
    float span = 420.;
    vec3 o = vec3(mod(aSeed.x * span + uPhase * (3. + 5. * aSeed.w), span) - span * .5, aSeed.y, aSeed.z);
    o.y += sin(uPhase * .3 + aSeed.w * 20.) * 4.;
    mat3 R = turn(aSeed2.xyz - .5, uPhase * (.12 + .2 * aSeed2.w) + aSeed.w * 30.);
    // Kept clear of the text until the cells rise.
    float room = mix(smoothstep(-25., 15., o.x), 1., smoothstep(.1, .5, uRise));
    float k = room * .34 * smoothstep(aSeed2.w * .7, aSeed2.w * .7 + .3, uCrowd);
    place(vec4(R * p * k + o, 1.), R * n);
    #else
    vec4 world = modelMatrix * vec4(p, 1.);
    vGlow = uScanOn * (1. - smoothstep(3.2, 4.2, abs(world.y - uScan)));
    vGlow = max(vGlow, uTag * (1. - smoothstep(7., 8., abs(d - 300.))));
    place(world, normalize(mat3(modelMatrix) * n));
    #endif
  }`;

const CELL = /* glsl */ `
  attribute vec4 aSeed; attribute vec4 aSeed2;
  ${SHARED}
  void main() {
    float span = 460., lane = aSeed.w;
    vec3 o;
    o.z = mix(-120., 45., aSeed.z);
    o.x = mod(aSeed.x * span + uPhase * mix(2., 7., lane), span) - span * .5;
    float thick = mix(34., 190., uRise);
    o.y = uHorizon - pow(aSeed.y, .8) * thick - (o.z + 40.) * .06;
    o.y += sin(uPhase * .35 + aSeed.x * 40.) * 1.6;
    vec2 away = o.xy - uPointer; float near = exp(-dot(away, away) / 900.);
    o.xy += normalize(away + .001) * near * 13.;
    mat3 R = turn(aSeed2.xyz - .5, aSeed2.w * 6.28 + uPhase * (.08 + .16 * lane) + near);
    float size = mix(10., 14., lane);
    vec3 n = normalize(normal);
    vTint = mix(vec3(.72, .03, .09), vec3(.9, .08, .17), aSeed2.x); vGlow = 0.;
    place(vec4(R * (position * size + n * uOut * 1.4) + o, 1.), R * n);
  }`;

const CARGO = /* glsl */ `
  attribute vec3 aSite; attribute vec3 aInfo; // which acid, bead along it, place on the chain
  uniform float uDock[7]; uniform float uScale;
  ${SHARED}
  void main() {
    float k = 0.;
    for (int i = 0; i < 7; i++) if (float(i) == aInfo.x) k = uDock[i];
    float e = smoothstep(0., 1., clamp(k * 1.35 - aInfo.y * .35, 0., 1.));
    vec3 from = vec3(-34. + aInfo.x * 9. + sin(aInfo.y * 7. + uTime) * 3., -92. - aInfo.y * 18., 34.);
    vec3 q = mix(from, aSite, e);
    q += vec3(sin(e * 3.1416) * 22., 0., sin(e * 3.1416) * 26.);
    q += domainShift(aInfo.z);
    vTint = vec3(.88, .05, .15); vGlow = 0.;
    float r = 1.85 * step(.002, k);
    place(modelMatrix * vec4(q + position * (r + uOut * step(.002, k)), 1.), normalize(mat3(modelMatrix) * normal));
  }`;

const TICK = /* glsl */ `
  attribute float aI; uniform float uShow, uFill;
  ${SHARED}
  void main() {
    float a = -aI / 72. * 6.28318 + 1.5708, on = smoothstep(aI / 90., aI / 90. + .2, uShow);
    float len = mod(aI, 24.) < .5 ? 2.1 : mod(aI, 6.) < .5 ? 1.5 : 1.;
    vec2 q = vec2(position.x * .85, position.y * 2.8 * len * on);
    vec2 dir = vec2(cos(a), sin(a));
    vec3 p = vec3(dir * (50. + q.y) + vec2(-dir.y, dir.x) * q.x, position.z * .5);
    vTint = aI < uFill ? vec3(.17, .02, .035) : vec3(1., .95, .76); vGlow = 1.;
    place(modelMatrix * vec4(p, 1.), vec3(0., 0., 1.));
  }`;

// Flat tones and an ink outline, after the way David Goodsell paints molecules.
const PAINT = /* glsl */ `
  uniform vec3 uFog; uniform vec2 uFogRange;
  varying vec3 vN; varying float vDepth; varying vec3 vTint; varying float vGlow;
  void main() {
    vec3 n = normalize(vN);
    float l = dot(n, normalize(vec3(-.35, .75, .6)));
    float tone = .56 + .24 * smoothstep(-.12, -.04, l) + .2 * smoothstep(.42, .5, l);
    vec3 c = vTint * vTint * tone;
    c += vec3(1., .95, .8) * .5 * smoothstep(.93, .955, l);
    #ifdef FLAT
    c = vTint * vTint;
    #else
    c = mix(c, vec3(.88, .02, .09) * (tone * 1.15), vGlow);
    #endif
    float fog = smoothstep(uFogRange.x, uFogRange.y, vDepth);
    gl_FragColor = vec4(mix(c, uFog, fog), 1.);
    #include <colorspace_fragment>
  }`;
const LINE = /* glsl */ `
  uniform vec3 uFog, uInk; uniform vec2 uFogRange;
  varying vec3 vN; varying float vDepth; varying vec3 vTint; varying float vGlow;
  void main() {
    gl_FragColor = vec4(mix(uInk, uFog, smoothstep(uFogRange.x, uFogRange.y, vDepth)), 1.);
    #include <colorspace_fragment>
  }`;

/** Where everything is at each step of the story. x and y are shares of the visible size. */
const KEYS = [
  { x: 0.2, y: 0.05, s: 0.98, rx: 0.1, ry: 0.8, rz: -0.12, load: 0, one: 0, all: 0, split: 0, scan: 0, tag: 0, ring: 0, crowd: 0.35, horizon: -44, rise: 0, speed: 1 },
  { x: 0.2, y: 0.03, s: 0.98, rx: 0.2, ry: 0.2, rz: 0.05, load: 1, one: 1, all: 0, split: 0, scan: 0, tag: 0, ring: 0, crowd: 0.1, horizon: -48, rise: 0, speed: 1 },
  { x: 0.2, y: 0.01, s: 0.8, rx: 0.1, ry: -0.1, rz: 0, load: 1, one: 1, all: 0, split: 1, scan: 1, tag: 0, ring: 0, crowd: 0, horizon: -62, rise: 0, speed: 1.2 },
  { x: 0.2, y: 0.02, s: 0.8, rx: 0.15, ry: 2.3, rz: 0, load: 1, one: 1, all: 0, split: 0, scan: 0, tag: 1, ring: 0, crowd: 0, horizon: -64, rise: 0, speed: 0.7 },
  { x: 0.2, y: 0.03, s: 0.74, rx: 0.05, ry: 3.1, rz: 0.1, load: 1, one: 1, all: 0, split: 0, scan: 0, tag: 0, ring: 1, crowd: 0.35, horizon: -60, rise: 0, speed: 0.04 },
  { x: 0.2, y: 0.06, s: 0.92, rx: 0.2, ry: 5.4, rz: -0.1, load: 1, one: 1, all: 1, split: 0, scan: 0, tag: 0, ring: 0, crowd: 1, horizon: -42, rise: 0, speed: 3 },
  { x: 0.2, y: 0.55, s: 0.92, rx: 0.4, ry: 6.4, rz: -0.1, load: 1, one: 1, all: 1, split: 0, scan: 0, tag: 0, ring: 0, crowd: 1, horizon: 78, rise: 1, speed: 4 },
];

export function createScene(canvas, { still = false, onTags = () => {} } = {}) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: "high-performance" });
  const small = Math.min(innerWidth, innerHeight) < 600;
  renderer.setPixelRatio(Math.min(devicePixelRatio, small ? 1.75 : 2));
  const scene = new THREE.Scene(), camera = new THREE.PerspectiveCamera(26, 1, 10, 900);
  camera.position.z = 230;

  const { tex, B } = frames();
  const u = {
    uTex: { value: tex }, uTime: { value: 0 }, uPhase: { value: 0 }, uSplit: { value: 0 }, uHorizon: { value: -36 }, uRise: { value: 0 },
    uPointer: { value: new THREE.Vector2(999, 999) }, uFold: { value: 0 }, uLoad: { value: 0 }, uScan: { value: 0 }, uScanOn: { value: 0 },
    uTag: { value: 0 }, uCrowd: { value: 0 }, uDock: { value: [0, 0, 0, 0, 0, 0, 0] }, uShow: { value: 0 }, uFill: { value: 0 },
    uFog: { value: PLASMA.clone() }, uInk: { value: INK.clone() },
  };
  // Every mesh is drawn twice: once a little larger and inside out in ink, then painted.
  const outlined = (parent, geometry, vertexShader, { line = 0.4, defines = {}, fog = [225, 420] } = {}) => {
    const range = { value: new THREE.Vector2(...fog) };
    const paint = new THREE.ShaderMaterial({ defines, vertexShader, fragmentShader: PAINT, uniforms: { ...u, uOut: { value: 0 }, uFogRange: range } });
    const ink = new THREE.ShaderMaterial({ defines, vertexShader, fragmentShader: LINE, side: THREE.BackSide, uniforms: { ...u, uOut: { value: line }, uFogRange: range } });
    return [paint, ink].map((m) => { const mesh = new THREE.Mesh(geometry, m); mesh.frustumCulled = false; parent.add(mesh); return mesh; });
  };
  const seeded = (() => { let x = 7; return () => ((x = (x * 16807) % 2147483647) / 2147483647); })();
  const instanced = (base, count, make) => {
    const g = new THREE.InstancedBufferGeometry();
    g.setIndex(base.index); for (const k of ["position", "normal"]) if (base.attributes[k]) g.setAttribute(k, base.attributes[k]);
    g.instanceCount = count;
    const lists = {};
    for (let i = 0; i < count; i++) for (const [k, v] of Object.entries(make(i))) (lists[k] ??= []).push(...[v].flat());
    for (const [k, v] of Object.entries(lists)) g.setAttribute(k, new THREE.InstancedBufferAttribute(new Float32Array(v), v.length / count));
    return g;
  };

  // Backdrop: pale at the top like separated plasma, dark below the cells.
  const back = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({
    depthTest: false, depthWrite: false,
    uniforms: { ...u, uTop: { value: PALE }, uMid: { value: PLASMA }, uLow: { value: AMBER }, uDeep: { value: DEEP }, uAspect: { value: 1 } },
    vertexShader: `varying vec2 v; void main() { v = position.xy; gl_Position = vec4(position.xy, 1., 1.); }`,
    fragmentShader: /* glsl */ `
      varying vec2 v; uniform vec3 uTop, uMid, uLow, uDeep; uniform float uHorizon, uPhase, uAspect;
      void main() {
        float y = v.y * 53. , edge = uHorizon + sin(v.x * uAspect * 5. + uPhase * .3) * 1.5;
        vec3 c = mix(uMid, uTop, smoothstep(-10., 60., y + v.x * 12.));
        c = mix(uLow, c, smoothstep(edge, edge + 34., y));
        // Streamlines
        float q = y * .32 + sin(v.x * uAspect * 1.7 + uPhase * .12) * 2.2 + sin(v.x * uAspect * .6 - uPhase * .07) * 3.;
        float line = smoothstep(.06, .0, abs(fract(q * .5) - .5) / max(fwidth(q * .5), .0001) * .05);
        c = mix(c, uTop * 1.12, line * .5 * smoothstep(edge, edge + 20., y));
        c = mix(uDeep, c, smoothstep(edge - 9., edge - 3., y));
        gl_FragColor = vec4(c, 1.);
        #include <colorspace_fragment>
      }`,
  }));
  back.renderOrder = -10; back.frustumCulled = false; scene.add(back);

  const molecule = new THREE.Group(); scene.add(molecule);
  const full = tube(1, small ? 8 : 10), ribbon = new THREE.BufferGeometry();
  ribbon.setAttribute("position", full.pos); ribbon.setIndex(full.idx);
  outlined(molecule, ribbon, RIBBON, { line: 0.42, fog: [240, 400] });

  const lig = data.lig.map((l) => l.slice(0, 60)), order = [2, 0, 1, 3, 4, 5, 6]; // the first to arrive is the package in the story
  const beads = [];
  order.forEach((site, k) => {
    const l = lig[site], n = l.length / 3;
    let home = 0; // the whole acid moves with one domain, the one its middle sits in
    for (let i = Math.floor(n / 2), best = 1e9, r = 0; r < RINGS; r += 6) { const e = (B[r].x - l[3 * i] / 10) ** 2 + (B[r].y - l[3 * i + 1] / 10) ** 2 + (B[r].z - l[3 * i + 2] / 10) ** 2; if (e < best) { best = e; home = r / RINGS; } }
    for (let i = 0; i < n; i++) for (const half of i < n - 1 ? [0, 0.5] : [0]) {
      const at = (j, c) => l[3 * j + c] / 10, p = [0, 1, 2].map((c) => (half ? (at(i, c) + at(i + 1, c)) / 2 : at(i, c)));
      beads.push({ aSite: p, aInfo: [k, (i + half) / n, home] });
    }
  });
  outlined(molecule, instanced(new THREE.IcosahedronGeometry(1, 3), beads.length, (i) => beads[i]), CARGO, { line: 0.5, fog: [260, 420] });

  const seeds = () => ({ aSeed2: [seeded(), seeded(), seeded(), seeded()] });
  const low = tube(6, 4), lowG = new THREE.BufferGeometry(); lowG.setAttribute("position", low.pos); lowG.setIndex(low.idx);
  outlined(scene, instanced(lowG, small ? 10 : 26, () => ({ aSeed: [seeded(), mix(-34, 56, seeded()), mix(-170, -45, seeded()), seeded()], ...seeds() })), RIBBON, { line: 0.75, defines: { CROWD: 1 }, fog: [215, 430] });

  // A red cell is a disc that is thinner in the middle.
  const profile = [];
  for (let i = 0; i <= 14; i++) { const q = i / 14, r = Math.sin((q * Math.PI)), z = 0.5 * Math.sqrt(Math.max(0, 1 - r * r)) * (0.21 + 2.0 * r * r - 1.12 * r ** 4) * 1.25; profile.push(new THREE.Vector2(r, q < 0.5 ? -z : z)); }
  const cell = new THREE.LatheGeometry(profile, small ? 16 : 20);
  outlined(scene, instanced(cell, small ? 230 : 430, () => ({ aSeed: [seeded(), seeded(), seeded(), seeded()], ...seeds() })), CELL, { line: 0.34, fog: [330, 900] });

  const dial = new THREE.Group(); scene.add(dial);
  outlined(dial, instanced(new THREE.BoxGeometry(1, 1, 1), 72, (i) => ({ aI: i })), TICK, { line: 0, defines: { FLAT: 1 }, fog: [900, 1000] })[1].visible = false;

  const now = { ...KEYS[0] }, want = { ...KEYS[0] };
  let progress = 0, aspect = 1, viewH = 1, started = 0, time = 0, spin = 0, running = false, visible = true;
  const pointer = new THREE.Vector2(0, 0), lean = new THREE.Vector2(0, 0), narrow = () => aspect < 0.95;

  function resize() {
    const w = canvas.clientWidth, h = canvas.clientHeight; if (!w || !h) return;
    renderer.setSize(w, h, false); aspect = w / h; camera.aspect = aspect; camera.updateProjectionMatrix();
    viewH = 2 * 230 * Math.tan((13 * Math.PI) / 180); back.material.uniforms.uAspect.value = aspect; draw(0);
  }
  /** Each step rests for a third of its length, then moves to the next. */
  function target() {
    const p = Math.min(KEYS.length - 1.0001, Math.max(0, progress)), i = Math.floor(p), t = smooth(0.3, 1, p - i);
    for (const k in want) want[k] = mix(KEYS[i][k], KEYS[i + 1][k], t);
    // The package docks before the protein changes shape.
    if (i === 0) { want.one = smooth(0.3, 0.8, p); want.load = smooth(0.62, 1, p); }
  }
  const corner = new THREE.Vector3();
  function draw(dt) {
    target();
    const ease = still || !dt ? 1 : 1 - Math.exp(-dt * 7);
    for (const k in now) now[k] = mix(now[k], want[k], ease);
    time += dt * Math.max(0.25, Math.min(1, now.speed)); spin += dt * now.speed;
    lean.lerp(pointer, still ? 0 : 1 - Math.exp(-dt * 3));
    u.uTime.value = time; u.uPhase.value += dt * now.speed * 1.6;
    u.uFold.value = still ? 1 : smooth(0, 1, (started += dt) / 3.4);
    u.uLoad.value = now.load; u.uSplit.value = now.split; u.uHorizon.value = now.horizon; u.uRise.value = now.rise; u.uCrowd.value = now.crowd;
    u.uDock.value[0] = now.one; for (let i = 1; i < 7; i++) u.uDock.value[i] = Math.min(1, Math.max(0, now.all * 2.2 - i * 0.2));
    u.uScanOn.value = now.scan; u.uTag.value = smooth(0.4, 1, now.tag); u.uScan.value = Math.sin(time * 0.9) * 40;
    const viewW = viewH * aspect, fit = narrow() ? Math.min(0.68, viewW / 80) : Math.min(1, (viewW * 0.5) / 84);
    molecule.position.set(narrow() ? -now.split * viewW * 0.13 : now.x * viewW, narrow() ? -viewH * 0.16 + now.y * viewH * 0.5 : now.y * viewH, 0);
    molecule.scale.setScalar(now.s * fit * (narrow() ? 1 - 0.24 * now.split : 1));
    molecule.rotation.set(now.rx + lean.y * 0.18, now.ry + Math.sin(spin * 0.22) * 0.28 + lean.x * 0.3, now.rz);
    dial.position.copy(molecule.position); dial.scale.setScalar(narrow() ? Math.min(fit * 0.86, viewW / 118) : fit * 0.8); dial.rotation.set(lean.y * 0.12 - 0.12, lean.x * 0.2 + 0.2, 0);
    dial.visible = now.ring > 0.01; u.uShow.value = now.ring * 1.4;
    renderer.render(scene, camera);
    onTags(now.tag, tagPoints);
  }
  /** Screen position of a residue on the loaded protein. */
  function tagPoints(residue) {
    corner.copy(B[residue * PER]); molecule.localToWorld(corner).project(camera);
    return [(corner.x * 0.5 + 0.5) * canvas.clientWidth, (-corner.y * 0.5 + 0.5) * canvas.clientHeight];
  }
  let last = 0;
  const loop = (ms) => { const dt = Math.min(0.05, (ms - last) / 1000 || 0); last = ms; draw(dt); };
  const sync = () => { const on = visible && !document.hidden && !still; if (on !== running) { running = on; last = performance.now(); renderer.setAnimationLoop(on ? loop : null); } };

  new ResizeObserver(resize).observe(canvas);
  new IntersectionObserver(([e]) => { visible = e.isIntersecting; sync(); }).observe(canvas);
  document.addEventListener("visibilitychange", sync);
  addEventListener("pointermove", (e) => {
    if (e.pointerType === "touch") return;
    pointer.set((e.clientX / innerWidth) * 2 - 1, (e.clientY / innerHeight) * 2 - 1);
    u.uPointer.value.set((pointer.x * viewH * aspect) / 2, (-pointer.y * viewH) / 2);
  }, { passive: true });
  resize(); sync();
  return {
    set progress(p) { progress = p; if (still) draw(0); },
    set held(hours) { u.uFill.value = hours; if (still) draw(0); },
        skipIntro() { started = 99; }, info: () => renderer.info.render, residues: N,
  };
}
