// SPDX-License-Identifier: MIT
// The script: every act is a function of its own time, so any frame can be
// drawn on its own. Metres, Y up; act() returns what both renderers draw.
import { Matrix4, Vector3, Quaternion, Euler } from 'three';
import { SMOKE, CLOUD, GLOW } from './textures.js';
const V = (x, y, z) => new Vector3(x, y, z), T = (x, y, z) => new Matrix4().makeTranslation(x, y, z), S = (x, y, z) => new Matrix4().makeScale(x, y, z);
const RX = a => new Matrix4().makeRotationX(a), RY = a => new Matrix4().makeRotationY(a), RZ = a => new Matrix4().makeRotationZ(a), M = (...m) => m.reduce((a, b) => a.multiply(b), new Matrix4());
const rad = Math.PI / 180, clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)), ease = x => { x = clamp(x); return x * x * (3 - 2 * x); }, mix = (a, b, t) => a + (b - a) * t, mix3 = (a, b, t) => a.map((x, i) => mix(x, b[i], t));
const ramp = (t, a, b) => ease((t - a) / (b - a)), hash = n => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); };
const cam = (pos, target, fov) => ({ pos, target, fov }), polar = (r, deg, y, c = V(0, 0, 0)) => V(c.x + r * Math.sin(deg * rad), c.y + y, c.z + r * Math.cos(deg * rad));

// sky keys: top, middle, horizon, ground at the horizon, ground below; stars 0-1
const SKY = {
  aurora: { c: [[26, 34, 84], [120, 92, 132], [255, 176, 104], [62, 78, 88], [44, 58, 40]], stars: .35 },
  manha: { c: [[44, 86, 164], [122, 160, 206], [255, 214, 164], [78, 104, 118], [52, 70, 50]], stars: 0 },
  alto: { c: [[14, 40, 116], [62, 116, 196], [188, 214, 236], [110, 150, 186], [24, 70, 128]], stars: 0 },
  estrato: { c: [[3, 6, 26], [10, 26, 84], [120, 170, 226], [104, 146, 190], [18, 56, 112]], stars: .6 },
  borda: { c: [[0, 0, 4], [2, 6, 26], [84, 142, 220], [84, 130, 184], [12, 44, 96]], stars: 1 },
  espaco: { c: [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]], stars: 1 },
};
const sky = (a, b = a, t = 0) => ({ c: SKY[a].c.map((x, i) => mix3(x, SKY[b].c[i], t)), stars: mix(SKY[a].stars, SKY[b].stars, t) });
const LIGHT = { dawn: { dir: [-.75, .38, .55], sun: [255, 206, 158], amb: [70, 74, 104] }, day: { dir: [-.62, .55, .56], sun: [255, 242, 222], amb: [72, 84, 108] }, space: { dir: [-.6, .5, .62], sun: [255, 252, 246], amb: [66, 70, 86] } };
const light = (a, b = a, t = 0) => { const p = LIGHT[a], q = LIGHT[b]; return { dir: mix3(p.dir, q.dir, t), sun: mix3(p.sun, q.sun, t), amb: mix3(p.amb, q.amb, t) }; };

export function makeTimeline(R, P, I, E) {
  const mesh = (m, mat, o = {}) => ({ mesh: m, m: mat, ...o });
  const BO = [45, 135, 225, 315].map(a => [3.85 * Math.sin(a * rad), 3.85 * Math.cos(a * rad)]);
  const boosters = m => BO.map(([x, z]) => mesh(R.booster, M(m, T(x, 0, z))));
  const stack = (m, o = {}) => [mesh(R.core, m), ...(o.noBoost ? [] : boosters(m)), mesh(R.s2, m), mesh(R.ship, m), ...(o.noLes ? [] : [mesh(R.les, m)])];
  const flame = (m, x, y, z, w, l, t) => mesh(R.fire, M(m, T(x, y, z), S(w * (1 + .06 * Math.sin(t * 61)), l * (1 + .1 * Math.sin(t * 47) + .07 * Math.sin(t * 83)), w * (1 + .06 * Math.sin(t * 61)))));
  const lift = (m, t, k = 1, y = 99) => { const l = Math.min(1, (y + 4.6) / 19); return [flame(m, 0, -1.6, 0, 1.9 * k, 1.5 * k * l, t), ...BO.map(([x, z], i) => flame(m, x, -1.3, z, .95 * k, 1.25 * k * l, t + i * .13))]; };
  const site = (arms = 0) => [
    mesh(P.ground, T(0, 0, 0), { layer: -3 }), mesh(P.hangar, M(T(-96, 0, -92), RY(.5)), { layer: -2 }), mesh(P.tank, T(34, 0, -30), { layer: -1 }), mesh(P.tank, T(46, 0, -20), { layer: -1 }),
    ...[[-32, 30], [34, 26], [-6, -38]].map(([x, z]) => mesh(P.mast, T(x, 0, z))), mesh(P.base, T(0, 0, 0), { layer: -.5 }), mesh(P.tower, T(0, 0, 0)),
    ...P.arms.map(a => mesh(a, M(T(-7.7, 0, 0), RY(arms * 1.5))))];
  const puff = (pos, size, i, set = SMOKE) => ({ sprite: set[i % set.length], pos, size });
  // the cloud at the base: born at t0 + i * dt, rolls outwards
  const padSmoke = (t, n, dt, grow = 1) => { const o = []; for (let i = 0; i < n; i++) { const a = t - i * dt; if (a < 0) continue; const an = hash(i) * 6.283, r = 3 + a * (5 + 5 * hash(i + 50)) / (1 + a * .16), s = (4 + 7 * (1 - Math.exp(-a * .7))) * (.8 + .5 * hash(i + 9)) * grow; o.push(puff(V(Math.sin(an) * r, -3.5 + s * .28 + a * .5 * hash(i + 70), Math.cos(an) * r), s, i)); } return o; };
  const vapour = (t, n = 6) => { const o = []; for (let i = 0; i < n; i++) { const a = ((t * .35 + hash(i)) % 1), y = i % 2 ? 26 : 12; o.push(puff(V(2.7 + a * 5, y - a * 4, 1.5 + hash(i + 3) * 2), .8 + a * 3, i)); } return o; };
  const trail = (alt, t, n) => { const o = []; for (let i = 0; i < n; i++) { const a = (i + (t * 9 % 1)) / n, y = alt - 12 - a * a * Math.min(alt + 6, 150), id = i + Math.floor(t * 9); if (y < -4) continue; o.push(puff(V((hash(id) - .5) * 5 * (.4 + a * 2), y, (hash(id + 8) - .5) * 5 * (.4 + a * 2)), 4 + 12 * a, id)); } return o; };
  const text = (s, x, y, o = {}) => ({ s, x, y, ...o });
  const ALT = t => t < 1.2 ? 0 : .62 * (t - 1.2) ** 2;
  // capsule and station share this frame: the nose of the ship points to 'dir'
  const shipAt = (p, roll, q = new Quaternion()) => new Matrix4().compose(p, q, V(1, 1, 1)).multiply(RX(-Math.PI / 2)).multiply(RY(roll)).multiply(T(0, -47, 0));
  const shipItems = (m, open, burn, t) => [mesh(R.ship, m), mesh(R.shipE, m), ...[0, 1].map(s => mesh(R.wing, M(m, T(0, 45.2, 0), RY(s * Math.PI), T(2.1, 0, 0), RY(-(1 - open) * 1.45), S(Math.max(.02, open), 1, 1)))), ...(burn > 0 ? [flame(m, 0, 41.4, 0, .75 * burn, .42 * burn, t)] : [])];
  const planet = track => [mesh(E.air, new Matrix4(), { planet: true, layer: -20 }), ...E.tiles.filter(m => { const w = (E.a1 - E.a0) / 3, a = E.a0 + m.col * w; return a < track + 32 && a + w > track - 32; }).map(m => mesh(m, RX(track * rad), { planet: true, layer: -10 }))];

  const acts = [
    { name: 'Alvorada', d: 8, pal: 'terra', trans: null, f(t) { const a = 205 + t * 5; return { cam: cam(polar(mix(126, 104, t / 8), a, mix(9, 24, ease(t / 8))), V(0, mix(36, 26, ease(t / 8)), 0), 42), sky: sky('aurora', 'manha', t / 26), light: light('dawn'), items: [...site(), ...stack(T(0, 0, 0)), ...vapour(t, 4)], fade: { k: 1 - ramp(t, 0, 1.6), c: [0, 0, 0] }, text: t > 1.8 && t < 7 ? [text('ÓRBITA', 128, 168, { px: 34 }), text('V9968 + GEO3D  ·  4 MB DE VRAM', 128, 194, { px: 10 })] : [] }; } },
    { name: 'Vista de baixo', d: 5, pal: 'terra', trans: 'cortina', f(t) { return { cam: cam(polar(mix(23, 19, t / 5), 18 + t * 5, -3.2), V(0, mix(17, 27, ease(t / 5)), 0), 68), sky: sky('aurora', 'manha', (8 + t) / 26), light: light('dawn'), items: [...site(), ...stack(T(0, 0, 0)), ...vapour(t + 3, 6)], text: [] }; } },
    { name: 'Braço da tripulação', d: 5, pal: 'terra', trans: 'caixa', f(t) { return { cam: cam(polar(mix(19, 23, t / 5), 52 - t * 9, 53), V(-1, 46.5, 0), 48), sky: sky('aurora', 'manha', (13 + t) / 26), light: light('dawn'), items: [...site(ramp(t, 1.2, 4.6)), ...stack(T(0, 0, 0)), ...vapour(t, 4)], text: [text('BRAÇO RECOLHENDO', 128, 200, { px: 10 })] }; } },
    { name: 'Ignição', d: 7, pal: 'terra', trans: 'empurra', f(t) { const n = 5 - Math.floor(t), on = t - 4.2, sh = on > 0 ? .16 : 0; return { cam: cam(polar(29, 38 + t * 2.2, 1.5).add(V(sh * Math.sin(t * 71), sh * Math.sin(t * 89), 0)), V(0, 4.2, 0), 52), sky: sky('aurora', 'manha', (18 + t) / 26), light: light('dawn'), items: [...site(1), ...stack(T(0, 0, 0)), ...(on > 0 ? lift(T(0, 0, 0), t, clamp(on * 1.6, .1, 1), 0) : []), ...(on > 0 ? padSmoke(on, 9, .24, .66) : vapour(t, 5))], fire: clamp(on), text: [text(n > 0 ? 'T - ' + n : 'IGNIÇÃO', 128, 188, { px: 26 })] }; } },
    { name: 'Decolagem 360°', d: 17, pal: 'terra', trans: null, f(t) { const y = ALT(t), m = M(T(0, y, 0), RY(t > 5 ? (t - 5) * .05 : 0)), a = 58 + 360 * ease((t - .6) / 15.4), r = mix(74, 66, ramp(t, 3, 12)); return { cam: cam(polar(r, a, mix(14, y + 12, ramp(t, 1, 8))), V(0, mix(20, y + 15, ramp(t, .5, 6)), 0), 52), sky: sky('manha', 'alto', ramp(t, 5, 17)), light: light('dawn', 'day', ramp(t, 3, 17)), items: [...(y < 150 ? site(1) : []), ...stack(m), ...lift(m, t, 1, y), ...padSmoke(t + 2.8, y < 110 ? 24 : 0, .2, 1.3), ...trail(y, t, y > 6 ? 14 : 0)], fire: 1, text: t > 1.4 && t < 4 ? [text('DECOLAGEM', 128, 194, { px: 18 })] : [] }; } },
    { name: 'Subida', d: 13, pal: 'terra', trans: 'nuvem', f(t) {
      const tilt = mix(6, 24, ease(t / 13)) * rad, m = M(RZ(-tilt), T(0, -26, 0)), sep = t - 9, k = Math.max(0, sep), cl = [];
      for (let i = 0; i < 10; i++) { const z = hash(i) * 2 - 1, sp = 46, h = ((hash(i + 40) * 190 - t * sp) % 190 + 190) % 190 - 95; if (t > 7 && hash(i + 7) < (t - 7) / 3) continue; cl.push({ ...puff(V((hash(i + 20) - .5) * 190, h, -70 - 60 * Math.abs(z)), 46 + 40 * hash(i + 60), i, CLOUD), layer: -5 }); }
      const bs = BO.map(([x, z], i) => mesh(R.booster, M(m, T(x, 0, z), T(x * k * .75, -k * k * 5.5, z * k * .75), T(0, 8, 0), new Matrix4().makeRotationAxis(V(z, 0, -x).normalize(), -k * .55), T(0, -8, 0))));
      return { cam: cam(polar(mix(62, 70, ease(t / 13)), 24 + t * 5, mix(-10, 16, ease(t / 13))), V(0, mix(-4, -8, ramp(t, 8, 12)), 0), 52), sky: sky('alto', 'estrato', ramp(t, 1, 12)), light: light('day', 'space', ramp(t, 5, 13)), items: [...cl, ...stack(m, { noBoost: 1 }), ...bs, flame(m, 0, -1.6, 0, 1.9, mix(1.5, 1.9, t / 13), t), ...(sep < 0 ? BO.map(([x, z], i) => flame(m, x, -1.3, z, .95, 1.25, t + i * .13)) : []), ...(sep > 0 && sep < 1.1 ? BO.map(([x, z], i) => ({ ...puff(V(x * 1.3, 15, z * 1.3).applyMatrix4(m), 1.5 + sep * 5, i), layer: 1 })) : [])], fire: 1, text: sep > .2 && sep < 3.4 ? [text('SEPARAÇÃO DOS PROPULSORES', 128, 198, { px: 11 })] : [] }; } },
    { name: '1º estágio', d: 9, pal: 'terra', trans: 'cortina', f(t) {
      const m = M(RZ(-58 * rad), T(0, -36, 0)), k = Math.max(0, t - 2.4), burn = t - 4.2, c1 = M(m, T(0, -k * 3.2 - Math.max(0, burn) ** 2 * 1.6, 0), T(0, 14, 0), RX(k * .07), RZ(k * .1), T(0, -14, 0));
      return { cam: cam(polar(mix(46, 58, ease(t / 9)), 330 + t * 7, mix(12, 5, ease(t / 9))), V(mix(-6, -2, ease(t / 9)), -2, 0), 52), sky: sky('estrato', 'borda', ramp(t, 0, 8)), light: light('space'), items: [mesh(R.core, c1), mesh(R.s2, m), mesh(R.ship, m), mesh(R.les, m), ...(k > 0 ? [mesh(R.s2e, m)] : []), ...(t < 1.8 ? [flame(m, 0, -1.6, 0, 1.9, 1.9 * clamp((1.8 - t) * 2), t)] : []), ...(burn > 0 ? [flame(m, 0, 26.2, 0, 1.5, clamp(burn * 2, .1, 1.15), t)] : []), ...(k > 0 && k < 1 ? [0, 1, 2, 3].map(i => ({ ...puff(V(3.4 * Math.sin(i * 1.57), 28.6, 3.4 * Math.cos(i * 1.57)).applyMatrix4(m), 1.2 + k * 4, i), layer: 1 })) : [])], fire: 1, text: t > 2.4 && t < 6 ? [text('SEPARAÇÃO DO 1º ESTÁGIO', 128, 198, { px: 11 })] : [] }; } },
    { name: 'Torre e 2º estágio', d: 9, pal: 'terra', trans: 'caixa', f(t) {
      const m = M(RZ(-74 * rad), T(0, -44, 0)), a = Math.max(0, t - 1.4), k = Math.max(0, t - 5.2), les = M(m, T(a * a * 1.2, a * 2 + a * a * 6, 0), T(0, 50, 0), RZ(-a * .5), T(0, -50, 0)), s2 = M(m, T(0, -k * 2.4 - k * k * .4, 0), T(0, 35, 0), RX(k * .09), RZ(-k * .08), T(0, -35, 0));
      return { cam: cam(polar(mix(30, 34, ease(t / 9)), 28 - t * 6, mix(9, 4, ease(t / 9))), V(mix(-3, 0, ramp(t, 1, 6)), 0, 0), 50), sky: sky('borda', 'espaco', ramp(t, 3, 9) * .8), light: light('space'), items: [mesh(R.s2, s2), mesh(R.s2e, s2), mesh(R.ship, m), ...(t < 4.6 ? [flame(m, 0, 26.2, 0, 1.5, 1.15 * clamp((4.6 - t) * 2), t)] : []), ...(a > 0 && a < 3 ? [mesh(R.les, les), ...(a < 1.2 ? [flame(M(les, T(0, 50.6, 0)), 0, 0, 0, .5, .3, t)] : [])] : a ? [] : [mesh(R.les, m)]), ...(k > 0 ? [mesh(R.shipE, m)] : []), ...(k > .3 && k < 1 ? [] : [])], fire: 1, fade: { k: ramp(t, 8.1, 9), c: [255, 255, 255] }, text: a > 0 && a < 2.4 ? [text('TORRE DE ESCAPE LIBERADA', 128, 198, { px: 11 })] : k > 0 && k < 2.6 ? [text('SEPARAÇÃO DO 2º ESTÁGIO', 128, 198, { px: 11 })] : [] }; } },
    { name: 'Em órbita', d: 15, pal: 'espaco', trans: null, f(t) { const m = shipAt(V(0, 0, 0), .5 + t * .05, new Quaternion().setFromEuler(new Euler(.12, -.35, 0))); return { cam: cam(polar(mix(13, 17, ease(t / 15)), 60 - t * 6, mix(3.2, 6.2, ease(t / 15))), V(0, mix(-.3, -1.6, ease(t / 15)), 0), 52), sky: sky('espaco'), light: { ...light('space'), dir: [mix(.6, .3, t / 15), mix(.95, 1.15, t / 15), .6] }, items: [...planet(mix(-6, 20, t / 15)), ...shipItems(m, ramp(t, 2.5, 6.5), t < 2 ? 1 - t / 2 : 0, t)], fire: 1, fade: { k: 1 - ramp(t, 0, 1.2), c: [255, 255, 255] }, text: t > 2 && t < 5.5 ? [text('EM ÓRBITA', 128, 24, { px: 20 })] : t > 7 && t < 12 ? [text('ALCÂNTARA FICOU PARA TRÁS', 128, 20, { px: 10 })] : [] }; } },
    { name: 'Aproximação da ISS', d: 20, pal: 'espaco', trans: 'zoom', f(t) {
      const d = 78 * Math.pow(1 - clamp(t / 16.5), 1.7), m = shipAt(V(0, 0, 6 + d + 3.5), .5), dk = t > 16.5, wide = ramp(t, 5, 10), close = ramp(t, 10.5, 15);
      const p1 = V(7, 7.5, 6 + d + 19), p2 = V(52, 26, 34), p3 = V(20, 8.5, 21), pos = p1.lerp(p2, wide).lerp(p3, close), tg = V(0, -9, 4).lerp(V(0, 0, 10), wide).lerp(V(0, -.5, 7), close);
      return { cam: cam(pos, tg, mix(50, 44, close)), sky: sky('espaco'), light: { ...light('space'), dir: [.4, 1.1, .6] }, items: [...planet(mix(20, 43.5, t / 20)), mesh(I.iss, new Matrix4(), { order: 0 }), mesh(I.wings, M(T(0, 4, -3.9), RX(.28))), ...shipItems(m, 1, 0, t), ...(t > 13 && t < 16.4 && (t * 2.3 % 1) < .3 ? [{ ...puff(V(2.6, 0, 6 + d + 2.6), 1.1, 1), layer: 1 }, { ...puff(V(-2.6, 0, 6 + d + 2.6), 1.1, 2), layer: 1 }] : [])], fire: 1, text: dk ? [text('ACOPLAGEM CONCLUÍDA', 128, 196, { px: 14 })] : t > 2 ? [text('DISTÂNCIA', 100, 200, { px: 10 }), ...Array.from(String(Math.max(0, d).toFixed(1)).replace('.', ',').padStart(4, ' ') + ' m', (c, i) => text(c, 138 + i * 7, 200, { px: 10 })).filter(x => x.s !== ' ')] : [] }; } },
    { name: 'Final', d: 13, pal: 'espaco', trans: 'cortina', f(t) { const m = shipAt(V(0, 0, 9.5), .5), s = mix(1.05, -.04, ease(t / 11)); return { cam: cam(polar(mix(46, 84, ease(t / 13)), 38 + t * 7, mix(12, 24, ease(t / 13))), V(0, mix(-2, -9, ease(t / 13)), 0), 48), sky: sky('espaco'), light: { ...light('space'), dir: [.62, s, .3 - t * .05], sun: mix3([255, 252, 246], [255, 150, 84], ramp(t, 4, 11)) }, items: [...planet(mix(70, 98, t / 13)), mesh(I.iss, new Matrix4()), mesh(I.wings, M(T(0, 4, -3.9), RX(.28))), ...shipItems(m, 1, 0, t)], fire: 1, fade: { k: ramp(t, 11.4, 13), c: [0, 0, 0] }, text: t > 2.5 ? [text('ÓRBITA', 128, 34, { px: 28 }), text('MMSOFT  ·  V9968 DE HRA!  ·  GEO3D', 128, 58, { px: 10 })] : [] }; } },
  ];
  let s = 0; for (const a of acts) { a.t0 = s; s += a.d; }
  return { acts, total: s, at(t) { t = ((t % s) + s) % s; let i = acts.length - 1; while (acts[i].t0 > t) i--; return [i, t - acts[i].t0]; } };
}
// transitions: rectangles copied from the two pages (HMMM), or the old page
// turned and scaled over the new one (LRMM)
export const TRANS = { cortina: 1, caixa: .9, empurra: .8, zoom: 1.5, nuvem: 1.4 };
export function blits(kind, p) {
  const W = 256, H = 212, o = [];
  if (kind === 'cortina') for (let i = 0; i < 16; i++) { const h = Math.round(clamp(p * 1.9 - i * .06) * 14); if (h < 14) o.push([0, i * 14 + h, W, 14 - h, 0, i * 14 + h]); }
  if (kind === 'caixa') { const e = ease(p), w = Math.round(W * e / 2) , h = Math.round(H * e / 2); o.push([0, 0, W, 106 - h, 0, 0], [0, 106 + h, W, 106 - h, 0, 106 + h], [0, 106 - h, 128 - w, 2 * h, 0, 106 - h], [128 + w, 106 - h, 128 - w, 2 * h, 128 + w, 106 - h]); }
  if (kind === 'empurra') { const x = Math.round(W * ease(p)); o.push([x, 0, W - x, H, 0, 0]); }
  for (const r of o) r[3] = Math.min(r[3], H - r[1], H - r[5]);
  return o.filter(r => r[2] > 0 && r[3] > 0);
}
