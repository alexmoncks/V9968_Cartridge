// SPDX-License-Identifier: MIT
// Texture atlases: 256 dots wide, 'stride' rows, and one copy for each of the 7
// light levels, as Geo3D reads them (row = level * TSTRIDE + v). One atlas a bank.
/* global LAND_MASK */
export const rnd = s => { let x = s | 0; return () => ((x = Math.imul(x ^ (x >>> 15), 0x2c1b3c6d) + 0x9e3779b9 | 0) >>> 0) / 4294967296; };
const canvas = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; const g = c.getContext('2d', { willReadFrequently: true }); return [c, g]; };
export class Atlas {
  constructor(name, bank, stride, levels, paint) {
    Object.assign(this, { name, bank, stride, levels, w: 256 });
    [this.canvas, this.g] = canvas(256, stride); paint(this.g);
    this.rgba = this.g.getImageData(0, 0, 256, stride).data;
    this.data = new Uint8Array(256 * stride * 7);
  }
  // colour of dot i in a light level
  shade(i, lv, amb) { const k = this.levels === 1 ? 1 : amb + (1 - amb) * lv / 6, d = this.rgba; return [d[i * 4] * k, d[i * 4 + 1] * k, d[i * 4 + 2] * k]; }
  opaque(i) { return this.rgba[i * 4 + 3] > 127; }
}
const noise = (g, x, y, w, h, a, seed) => { const r = rnd(seed); for (let i = 0; i < w * h / 5; i++) { g.fillStyle = r() < .5 ? `rgba(0,0,0,${a})` : `rgba(255,255,255,${a})`; g.fillRect(x + r() * w | 0, y + r() * h | 0, 1 + r() * 2 | 0, 1); } };
const vtext = (g, s, x, y, px, col) => { g.save(); g.translate(x, y); g.rotate(-Math.PI / 2); g.fillStyle = col; g.font = `900 ${px}px Arial, sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(s, 0, 0); g.restore(); };

export const rocketAtlas = () => new Atlas('foguete', 1, 144, 7, g => {
  // first stage 0-63: white tank, black quarters at the ends, name
  g.fillStyle = '#ecebe6'; g.fillRect(0, 0, 256, 64);
  g.fillStyle = '#d2d2cf'; for (let x = 0; x < 256; x += 21.33) g.fillRect(x | 0, 0, 1, 64);
  for (const y of [15, 31, 47]) g.fillRect(0, y, 256, 1);
  g.fillStyle = '#191b20'; for (const x of [0, 128]) { g.fillRect(x, 0, 64, 7); g.fillRect(x + 64, 7, 64, 7); g.fillRect(x, 57, 64, 7); }
  g.fillStyle = '#d2321e'; g.fillRect(0, 53, 256, 3);
  for (const x of [32, 96, 160, 224]) vtext(g, x % 128 === 32 ? 'V9968' : 'GEO3D', x, 34, 15, x % 128 === 32 ? '#1b2f7d' : '#c22c1a');
  // second stage 64-95
  g.fillStyle = '#e4e4e0'; g.fillRect(0, 64, 256, 32); g.fillStyle = '#1b2f7d'; g.fillRect(0, 68, 256, 5); g.fillStyle = '#e8a51c'; g.fillRect(0, 74, 256, 1);
  g.fillStyle = '#c9c9c6'; for (let x = 0; x < 256; x += 32) g.fillRect(x, 76, 1, 20);
  g.fillStyle = '#1b2f7d'; g.font = '900 13px Arial, sans-serif'; g.textBaseline = 'middle'; g.textAlign = 'center'; for (const x of [32, 96, 160, 224]) g.fillText('MMSOFT', x, 87, 56);
  // interstage 96-111
  g.fillStyle = '#2a2d33'; g.fillRect(0, 96, 256, 16); g.fillStyle = '#4b5058'; for (let x = 2; x < 256; x += 8) g.fillRect(x, 98, 4, 12);
  // capsule 112-127 (0-127), heat shield (128-191), engine plate (192-255)
  g.fillStyle = '#c4c7cb'; g.fillRect(0, 112, 128, 16); g.fillStyle = '#9da1a8'; for (let x = 0; x < 128; x += 16) g.fillRect(x, 112, 1, 16); g.fillRect(0, 124, 128, 1);
  g.fillStyle = '#15202e'; for (const x of [6, 38, 70, 102]) g.fillRect(x, 115, 6, 5); g.fillStyle = '#6fa8d6'; for (const x of [6, 38, 70, 102]) g.fillRect(x, 115, 3, 2);
  g.fillStyle = '#4a3526'; g.fillRect(128, 112, 64, 16); noise(g, 128, 112, 64, 16, .25, 5);
  // boosters and service module 128-143: panels, rivets, a flag stripe
  g.fillStyle = '#e9e9e5'; g.fillRect(0, 128, 256, 16); g.fillStyle = '#bcbfc3'; for (let x = 0; x < 256; x += 32) g.fillRect(x, 128, 1, 16); g.fillRect(0, 135, 256, 1);
  for (let x = 0; x < 256; x += 64) { g.fillStyle = '#1f8a4c'; g.fillRect(x + 8, 130, 16, 4); g.fillStyle = '#f0c52a'; g.fillRect(x + 13, 130, 6, 4); g.fillStyle = '#30343c'; g.fillRect(x + 40, 138, 8, 4); g.fillStyle = '#9ea2a8'; g.fillRect(x + 36, 130, 18, 1); }
  g.fillStyle = '#33363c'; g.fillRect(192, 112, 64, 16); noise(g, 192, 112, 64, 16, .2, 6);
});
export const padAtlas = () => new Atlas('plataforma', 2, 128, 7, g => {
  // truss with holes (0,0)-(63,63)
  g.clearRect(0, 0, 256, 128); g.strokeStyle = '#a8482c'; g.lineWidth = 4;
  for (const y of [0, 32]) { g.beginPath(); g.moveTo(2, y); g.lineTo(62, y + 32); g.moveTo(62, y); g.lineTo(2, y + 32); g.stroke(); }
  g.fillStyle = '#c25a38'; g.fillRect(0, 0, 5, 64); g.fillRect(59, 0, 5, 64); for (const y of [0, 30, 60]) g.fillRect(0, y, 64, 4);
  // concrete (64,0)
  g.fillStyle = '#8f8b82'; g.fillRect(64, 0, 64, 64); noise(g, 64, 0, 64, 64, .10, 9); g.fillStyle = '#6f6c66'; g.fillRect(64, 0, 64, 1); g.fillRect(64, 0, 1, 64); g.fillRect(96, 0, 1, 64); g.fillRect(64, 32, 64, 1);
  // hazard border and steel (128,0)
  g.fillStyle = '#6b7078'; g.fillRect(128, 0, 64, 64); noise(g, 128, 0, 64, 64, .1, 3); g.save(); g.beginPath(); g.rect(128, 0, 64, 10); g.clip(); g.fillStyle = '#e8b21e'; g.fillRect(128, 0, 64, 10); g.fillStyle = '#17181a'; for (let x = 120; x < 200; x += 12) { g.beginPath(); g.moveTo(x, 10); g.lineTo(x + 6, 10); g.lineTo(x + 14, 0); g.lineTo(x + 8, 0); g.fill(); } g.restore();
  g.fillStyle = '#4a4e55'; for (let y = 16; y < 64; y += 12) g.fillRect(128, y, 64, 1); for (let x = 128; x < 192; x += 16) g.fillRect(x, 10, 1, 54);
  // windows (192,0)
  g.fillStyle = '#b9b7ae'; g.fillRect(192, 0, 64, 64); g.fillStyle = '#2d3b4d'; for (let y = 8; y < 60; y += 13) for (let x = 197; x < 252; x += 10) g.fillRect(x, y, 6, 7);
  // arm (0,64)-(127,95)
  g.fillStyle = '#8f959c'; g.fillRect(0, 64, 128, 32); g.fillStyle = '#5d636b'; for (let x = 0; x < 128; x += 12) { g.fillRect(x, 64, 2, 32); } g.fillRect(0, 64, 128, 3); g.fillRect(0, 93, 128, 3); g.fillStyle = '#26303c'; for (let x = 5; x < 128; x += 24) g.fillRect(x, 72, 14, 9);
  // grass and road (0,96)
  g.fillStyle = '#5c7a3a'; g.fillRect(0, 96, 128, 32); noise(g, 0, 96, 128, 32, .16, 21);
  // hangar (128,64)-(255,127)
  g.fillStyle = '#d9d7cf'; g.fillRect(128, 64, 128, 64); g.fillStyle = '#b5b3ab'; for (let x = 128; x < 256; x += 8) g.fillRect(x, 64, 1, 64); g.fillStyle = '#3a4552'; g.fillRect(172, 82, 40, 46); g.fillStyle = '#525e6c'; for (let y = 84; y < 128; y += 5) g.fillRect(172, y, 40, 1);
  g.fillStyle = '#1b2f7d'; g.font = '900 14px Arial, sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText('ALCÂNTARA', 192, 73, 110);
});
const puff = (g, x, y, r, seed, c0, c1, blobs, flat = 1) => {
  const q = rnd(seed), pts = []; for (let i = 0; i < blobs; i++) { const a = q() * 6.28, d = Math.sqrt(q()) * r * .62; pts.push([x + Math.cos(a) * d, y + Math.sin(a) * d * flat, r * (.24 + q() * .22)]); }
  pts.sort((a, b) => b[1] - a[1]);
  for (const [px, py, pr] of pts) for (let k = 0; k < 4; k++) { const t = k / 3; g.fillStyle = `rgb(${c0.map((c, i) => c + (c1[i] - c) * t | 0)})`; g.beginPath(); g.arc(px - pr * .22 * t, py - pr * .3 * t, pr * (1 - t * .55), 0, 7); g.fill(); }
};
export const SMOKE = [[0, 0, 64, 64], [64, 0, 64, 64], [128, 0, 64, 64], [192, 0, 64, 64]], CLOUD = [[0, 64, 64, 64], [64, 64, 64, 64], [128, 64, 64, 64], [192, 64, 64, 64]], GLOW = [[0, 128, 64, 64], [64, 128, 64, 64]];
export const smokeAtlas = () => new Atlas('fumaça e nuvens', 3, 192, 1, g => {
  for (let i = 0; i < 4; i++) puff(g, 32 + 64 * i, 32, 30, 40 + i, [120, 116, 116], [238, 234, 228], 20);
  // square: LRMM has one step for both axes
  for (let i = 0; i < 4; i++) { g.save(); g.beginPath(); g.rect(64 * i, 64, 64, 64); g.clip(); puff(g, 32 + 64 * i, 98, 29, 60 + i, [176, 192, 214], [252, 252, 252], 26, .55); g.restore(); }
  for (let i = 0; i < 2; i++) puff(g, 32 + 64 * i, 160, 30, 80 + i, [214, 74, 18], [255, 236, 150], 18);
});
export const issAtlas = () => new Atlas('estação', 11, 128, 7, g => {
  g.fillStyle = '#20306a'; g.fillRect(0, 0, 128, 64); g.fillStyle = '#c99a3a'; for (let x = 0; x < 128; x += 8) g.fillRect(x, 0, 1, 64); for (let y = 0; y < 64; y += 8) g.fillRect(0, y, 128, 1); g.fillStyle = '#e0c070'; g.fillRect(0, 30, 128, 4); g.fillStyle = '#31489a'; for (let y = 2; y < 64; y += 8) for (let x = 2; x < 128; x += 16) if (y < 28 || y > 34) g.fillRect(x, y, 3, 2);
  g.fillStyle = '#e6e8ea'; g.fillRect(128, 0, 64, 64); g.fillStyle = '#c2c7cc'; for (let y = 0; y < 64; y += 8) g.fillRect(128, y, 64, 1); g.fillRect(159, 0, 2, 64);
  g.fillStyle = '#8c9198'; g.fillRect(192, 0, 64, 64); g.fillStyle = '#5a5f67'; g.beginPath(); g.arc(224, 32, 26, 0, 7); g.fill(); g.fillStyle = '#c8ccd0'; g.beginPath(); g.arc(224, 32, 20, 0, 7); g.fill(); g.fillStyle = '#2a2f36'; g.beginPath(); g.arc(224, 32, 12, 0, 7); g.fill();
  g.fillStyle = '#d3d5d6'; g.fillRect(0, 64, 256, 32); g.fillStyle = '#a4a8ad'; for (let x = 0; x < 256; x += 16) g.fillRect(x, 64, 1, 32); g.fillRect(0, 72, 256, 1); g.fillRect(0, 87, 256, 1); g.fillStyle = '#7b8087'; for (let x = 5; x < 256; x += 32) g.fillRect(x, 76, 6, 6); g.fillStyle = '#b98a3a'; for (let x = 24; x < 256; x += 64) g.fillRect(x, 74, 5, 10);
  g.fillStyle = '#b7bbc0'; g.fillRect(0, 96, 256, 32); g.fillStyle = '#6c7178'; for (let x = 0; x < 256; x += 16) { g.fillRect(x, 96, 2, 32); g.fillRect(x + 8, 104, 1, 16); } g.fillRect(0, 96, 256, 2); g.fillRect(0, 126, 256, 2); g.fillStyle = '#caa24a'; for (let x = 4; x < 256; x += 32) g.fillRect(x, 102, 9, 18);
});

// ---------------------------------------------------------------- the Earth
// A strip along the orbit: x = 174 degrees of track, y = 66 degrees across, in
// 3 x 2 tiles of 256 x 146 (7 levels: 1022 rows, one bank a tile).
export const EARTH = { cols: 3, rows: 2, tw: 256, th: 146, a0: -40, a1: 134, b: 33, lat: -2.3, lon: -44.4, az: 38.4 };
const rad = Math.PI / 180;
export function earthDirs() {
  const { lat, lon, az } = EARTH, P = [Math.cos(lat * rad) * Math.cos(lon * rad), Math.cos(lat * rad) * Math.sin(lon * rad), Math.sin(lat * rad)];
  const E = [-Math.sin(lon * rad), Math.cos(lon * rad), 0], N = [-Math.sin(lat * rad) * Math.cos(lon * rad), -Math.sin(lat * rad) * Math.sin(lon * rad), Math.cos(lat * rad)];
  const D = [0, 1, 2].map(k => N[k] * Math.cos(az * rad) + E[k] * Math.sin(az * rad));
  return { P, D, R: [D[1] * P[2] - D[2] * P[1], D[2] * P[0] - D[0] * P[2], D[0] * P[1] - D[1] * P[0]] };
}
const h3 = (x, y, z) => { let n = Math.imul(x, 374761393) + Math.imul(y, 668265263) + Math.imul(z, 1440662683) | 0; n = Math.imul(n ^ n >>> 13, 1274126177); return ((n ^ n >>> 16) >>> 0) / 4294967296; };
const vn = (x, y, z) => { const X = Math.floor(x), Y = Math.floor(y), Z = Math.floor(z), s = t => t * t * (3 - 2 * t), a = s(x - X), b = s(y - Y), c = s(z - Z), m = (p, q, t) => p + (q - p) * t;
  return m(m(m(h3(X, Y, Z), h3(X + 1, Y, Z), a), m(h3(X, Y + 1, Z), h3(X + 1, Y + 1, Z), a), b), m(m(h3(X, Y, Z + 1), h3(X + 1, Y, Z + 1), a), m(h3(X, Y + 1, Z + 1), h3(X + 1, Y + 1, Z + 1), a), b), c); };
const fbm = (p, f, o) => { let v = 0, a = .5, t = 0; for (let i = 0; i < o; i++) { v += a * vn(p[0] * f + 7 * i, p[1] * f, p[2] * f); t += a; a *= .5; f *= 2.07; } return v / t; };
const DRY = [[22, 8, 9, 30, 1], [23, 46, 9, 12, 1], [32, 55, 6, 9, .8], [42, 62, 7, 18, .8], [-23, 20, 6, 7, .8], [-23, -69, 8, 3, .8], [-9, -41, 5, 5, .55], [40, -4, 3, 4, .4]];
export function earthTiles() {
  const mask = Uint8Array.from(atob(LAND_MASK), c => c.charCodeAt(0)), { cols, rows, tw, th, a0, a1, b } = EARTH, W = cols * tw, H = rows * th, { P, D, R } = earthDirs();
  const land = (la, lo) => { const x = Math.min(1439, (lo + 180) * 4 | 0), y = Math.min(719, (90 - la) * 4 | 0), i = y * 1440 + x; return mask[i >> 3] >> (7 - (i & 7)) & 1; };
  const [day, dg] = canvas(W, H), [night, ng] = canvas(W, H), di = dg.createImageData(W, H), ni = ng.createImageData(W, H), mix = (p, q, t) => p.map((c, i) => c + (q[i] - c) * t);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const A = (a0 + (a1 - a0) * (x + .5) / W) * rad, B = b * (1 - 2 * (y + .5) / H) * rad, cb = Math.cos(B), p = [0, 1, 2].map(k => cb * (Math.cos(A) * P[k] + Math.sin(A) * D[k]) - Math.sin(B) * R[k]);
    const la = Math.asin(p[2]) / rad, lo = Math.atan2(p[1], p[0]) / rad, L = land(la, lo), n = fbm(p, 9, 4); let c;
    if (L) {
      let dry = 0; for (const [a, o, ra, ro, k] of DRY) dry = Math.max(dry, k * Math.min(1, Math.max(0, 1.6 - 1.3 * Math.hypot((la - a) / ra, (lo - o) / ro)) + (n - .5)));
      const trop = Math.max(0, 1 - Math.abs(la) / 16); c = mix(mix([104, 132, 62], [30, 92, 34], trop), [206, 170, 108], Math.max(0, Math.min(1, dry))); c = mix(c, [120, 100, 70], Math.max(0, n - .55) * 1.6);
      const ice = Math.max(0, Math.min(1, (la - 58) / 10 + n - .5)); c = mix(c, [236, 242, 246], ice);
    } else {
      let co = 0; for (const [dx, dy] of [[1.2, 0], [-1.2, 0], [0, 1.2], [0, -1.2]]) co += land(Math.max(-89, Math.min(89, la + dy)), ((lo + dx + 540) % 360) - 180); c = mix([12, 44, 106], [32, 104, 146], co / 4 * .8 + n * .15);
    }
    const w = fbm([p[0] + .1 * n, p[1], p[2] - .1 * n], 5.5, 5), cl = Math.max(0, Math.min(1, (w - .53) * 6)); c = mix(c, [250, 252, 255], cl * .92);
    const o = (y * W + x) * 4; di.data.set([...c, 255], o);
    const city = L && la > -36 && h3(x, y, 77) > (la > 34 && lo > -12 && lo < 45 ? .90 : la < 0 && lo > -52 ? .94 : .98) && fbm(p, 30, 2) > .42; ni.data.set(city ? [255, 206, 116, 255] : [...mix([3, 6, 16], [20, 26, 40], cl * .6), 255], o);
  }
  dg.putImageData(di, 0, 0); ng.putImageData(ni, 0, 0);
  const tiles = [];
  for (let r = 0; r < rows; r++) for (let q = 0; q < cols; q++) {
    const a = new Atlas(`Terra ${q + 1}${'ab'[r]}`, 5 + r * cols + q, th, 7, g => g.drawImage(day, -q * tw, -r * th)), nd = ng.getImageData(q * tw, r * th, tw, th).data;
    a.shade = (i, lv) => { const k = [0, .36, .62, .8, .91, .97, 1][lv], nk = [1, .5, .1, 0, 0, 0, 0][lv], d = a.rgba; return [0, 1, 2].map(j => Math.min(255, d[i * 4 + j] * k + nd[i * 4 + j] * nk)); };
    tiles.push(a);
  }
  return { tiles, day, night };
}

// ---------------------------------------------------------------- palette
// One palette for all the atlases of an act: median cut to 'n' colours from 'first' on
export function quantise(atlases, first, n, amb) {
  const hist = new Uint32Array(32768), q = c => (c[0] >> 3 << 10) | (c[1] >> 3 << 5) | c[2] >> 3, keep = [];
  for (const a of atlases) { const N = 256 * a.stride, lv = a.levels, buf = new Uint16Array(N * lv); keep.push(buf); const step = a.name.startsWith('Terra') ? .4 : 1;
    for (let l = 0; l < lv; l++) for (let i = 0; i < N; i++) if (a.opaque(i)) { const c = q(a.shade(i, l, amb)); buf[l * N + i] = c + 1; hist[c] += step * 10 | 0; } }
  let boxes = [[...hist.keys()].filter(c => hist[c]).map(c => [c >> 10, c >> 5 & 31, c & 31, Math.sqrt(hist[c]), c])];
  const info = b => { let k = 0, best = -1; for (let j = 0; j < 3; j++) { let lo = 99, hi = -1; for (const p of b) { lo = Math.min(lo, p[j]); hi = Math.max(hi, p[j]); } const e = (hi - lo) * [1, 1.2, .8][j]; if (e > best) { best = e; k = j; } } return [k, best]; };
  let meta = boxes.map(info);
  while (boxes.length < n) {
    let bi = -1, bs = 0; boxes.forEach((b, i) => { const w = b.length > 1 ? meta[i][1] * Math.pow(b.reduce((s, p) => s + p[3], 0), .35) : 0; if (w > bs) { bs = w; bi = i; } });
    if (bi < 0) break;
    const b = boxes[bi], k = meta[bi][0]; b.sort((p, r) => p[k] - r[k]); const tot = b.reduce((s, p) => s + p[3], 0); let s = 0, i = 0; while (i < b.length - 2 && s + b[i][3] < tot / 2) s += b[i++][3];
    boxes.splice(bi, 1, b.slice(0, i + 1), b.slice(i + 1)); meta.splice(bi, 1, info(boxes[bi]), info(boxes[bi + 1]));
  }
  const pal = boxes.map(b => { const t = b.reduce((s, p) => s + p[3], 0); return [0, 1, 2].map(j => Math.round(b.reduce((s, p) => s + p[j] * p[3], 0) / t)); });
  const near = new Int16Array(32768).fill(-1), find = c => { if (near[c] < 0) { const r = c >> 10, g = c >> 5 & 31, b = c & 31; let m = 1e9; pal.forEach((p, i) => { const d = 2 * (p[0] - r) ** 2 + 4 * (p[1] - g) ** 2 + 1.5 * (p[2] - b) ** 2; if (d < m) { m = d; near[c] = i; } }); } return near[c]; };
  const out = atlases.map((a, k) => { const N = 256 * a.stride, d = new Uint8Array(N * 7), b = keep[k]; for (let i = 0; i < b.length; i++) d[i] = b[i] ? first + find(b[i] - 1) : 0; return { data: d, stride: a.stride, bank: a.bank, name: a.name }; });
  return { pal, atlases: out };
}
