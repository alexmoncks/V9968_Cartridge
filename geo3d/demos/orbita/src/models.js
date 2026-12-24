// SPDX-License-Identifier: MIT
import { Mesh, MAT as M } from './mesh.js';
import { EARTH } from './textures.js';
const U = 128; // 1/128 m: 16 bits reach 256 m
const bell = (m, x, z, y, r0, r1, h, seg = 8) => { m.lathe([[r1, y - h, { mat: M.aco }], [r0, y, null]], seg, { x, z }); m.lathe([[r0 * .4, y - h * .5, { mat: M.escuro }], [r1 * .96, y - h + .02, null]], seg, { x, z }); };
export function rocket() {
  const core = new Mesh('1º estágio', U, { atlas: 'rocket', at: [0, 14, 0] });
  for (const [x, z] of [[1.15, 1.15], [-1.15, 1.15], [1.15, -1.15], [-1.15, -1.15]]) bell(core, x, z, 0, .45, .95, 1.8);
  core.lathe([[0, 0, { mat: M.escuro }], [2.6, 0, { mat: M.claro }], [2.6, 3, { wrap: [0, 63.9, 256, 32] }], [2.6, 14, { wrap: [0, 32, 256, 0] }], [2.6, 26, { wrap: [0, 111, 256, 96] }], [2.6, 29, { mat: M.escuro }], [0, 28.6]].map(p => p), 12);
  for (let k = 0; k < 4; k++) { const a = k * Math.PI / 2, c = Math.cos(a), s = Math.sin(a), r = (x, y, z) => [x * c + z * s, y, z * c - x * s]; core.both([r(0, 0, 2.6), r(0, -.6, 4.6), r(0, 1.6, 4.6), r(0, 5, 2.6)], { mat: M.vermelho }); }
  const booster = new Mesh('propulsor', U, { atlas: 'rocket', at: [0, 8, 0] });
  bell(booster, 0, 0, .3, .5, .85, 1.7);
  booster.lathe([[0, .3, { mat: M.escuro }], [1.15, .3, { mat: M.laranja }], [1.15, 2, { wrap: [0, 143.9, 256, 128] }], [1.15, 8, { mat: M.laranja }], [1.15, 9, { wrap: [0, 143.9, 256, 128] }], [1.15, 15, { mat: M.vermelho }], [0, 19, null]], 8);
  const s2 = new Mesh('2º estágio', U, { atlas: 'rocket', at: [0, 35, 0] });
  s2.lathe([[2.6, 29, { wrap: [0, 95.9, 256, 64] }], [2.6, 40, { mat: M.escuro }], [2.2, 42.6, { mat: M.escuro }], [0, 42.6]], 12);
  const s2e = new Mesh('motor do 2º', U, { at: [0, 28, 0] }); s2e.lathe([[0, 29, { mat: M.escuro }], [2.6, 29, null]], 12); bell(s2e, 0, 0, 29, .5, 1.5, 2.6, 10);
  const ship = new Mesh('nave', U, { atlas: 'rocket', at: [0, 47, 0] });
  ship.lathe([[0, 42.7, { mat: M.escuro }], [2.2, 42.7, { mat: M.aco }], [2.2, 43.6, { wrap: [0, 143.9, 256, 128] }], [2.2, 46.9, { mat: M.dourado }], [2.2, 47.3, { wrap: [0, 127.9, 128, 112] }], [.75, 50, { mat: M.claro }], [.6, 50.5, { mat: M.escuro }], [0, 50.5]], 12);
  const shipE = new Mesh('motor da nave', U, { at: [0, 42, 0] }); bell(shipE, 0, 0, 42.8, .35, .8, 1.3);
  const les = new Mesh('torre de escape', U, { at: [0, 53, 0] });
  les.lathe([[2.24, 47.3, { mat: M.branco }], [.5, 51.2, { mat: M.vermelho }], [.4, 55.4, { mat: M.branco }], [0, 57, null]], 8);
  // the wing of the ship, hinged at x = 0
  const wing = new Mesh('painel solar', U, { atlas: 'iss', at: [3.5, 0, 0] });
  for (let k = 0; k < 3; k++) wing.both([[.3 + k * 2.2, -.95, 0], [2.4 + k * 2.2, -.95, 0], [2.4 + k * 2.2, .95, 0], [.3 + k * 2.2, .95, 0]], { uv: [[0, 63], [40, 63], [40, 0], [0, 0]] });
  // exhaust: the light level of every ring is fixed by its normal, the palette moves
  const fire = new Mesh('chama', U, { fire: true, at: [0, -5, 0] });
  const ring = [[.75, 0, 6], [1.15, -1.6, 5], [1.25, -4, 4], [1.05, -7, 3], [.7, -10.5, 1], [0, -14, 0]];
  for (let b = 0; b < 5; b++) { const [r0, y0, l] = ring[b], [r1, y1] = ring[b + 1]; fire.lathe([[r1, y1, k => ({ mat: k & 1 ? M.fogoA : M.fogoB, lv: l })], [r0, y0, null]], 8); }
  return { core, booster, s2, s2e, ship, shipE, les, wing, fire };
}
export function pad() {
  const tex = (u, v, w, h) => ({ uvr: [u, v, u + w - .1, v + h - .1] }), steel = tex(128, 0, 64, 64), truss = tex(0, 0, 64, 64), arm = tex(0, 64, 128, 32);
  const base = new Mesh('base', U, { atlas: 'pad', at: [-2, -3, 0] });
  for (let k = 0; k < 3; k++) { const x = -14 + k * 8; base.box(x, -6, -8, x + 8, -1.9, 8, { pz: steel, nz: steel, px: k === 2 ? steel : null, nx: k === 0 ? steel : null, py: { mat: M.aco }, ny: null }); }
  for (const [x, z] of [[3.6, 3.6], [-3.6, 3.6], [3.6, -3.6], [-3.6, -3.6]]) base.box(x - .5, -1.9, z - .5, x + .5, .2, z + .5, { mat: M.dourado });
  const tower = new Mesh('torre', U, { atlas: 'pad', timp: true, at: [-10.5, 26, 0] });
  for (let k = 0; k < 7; k++) { const y = -1.9 + k * 8.3, Y = y + 8.3, x0 = -13.5, x1 = -7.8, z = 2.9, uv = [[0, 63.9], [63.9, 63.9], [63.9, 0], [0, 0]];
    tower.both([[x0, y, z], [x1, y, z], [x1, Y, z], [x0, Y, z]], { uv }); tower.both([[x1, y, -z], [x0, y, -z], [x0, Y, -z], [x1, Y, -z]], { uv }); tower.both([[x1, y, z], [x1, y, -z], [x1, Y, -z], [x1, Y, z]], { uv }); tower.both([[x0, y, -z], [x0, y, z], [x0, Y, z], [x0, Y, -z]], { uv });
    tower.both([[x0, Y, z], [x1, Y, z], [x1, Y, -z], [x0, Y, -z]], { mat: M.aco }); }
  tower.box(-10.9, 56.2, -.4, -10.1, 66, .4, { mat: M.vermelho });
  const arms = [18, 34, 46.5].map((y, i) => { const m = new Mesh('braço ' + (i + 1), U, { atlas: 'pad', at: [2.4, 0, 0] }); m.box(0, y, -1, 5.1, y + 2.4, 1, { pz: arm, nz: arm, px: tex(192, 0, 24, 24), nx: null, py: { mat: M.aco }, ny: { mat: M.escuro } }); m.at = [2.5, y, 0]; return m; });
  const ground = new Mesh('pátio', U, { atlas: 'pad', at: [0, -6, 0] });
  for (let i = -3; i < 3; i++) for (let j = -3; j < 3; j++) { const c = Math.max(Math.abs(i + .5), Math.abs(j + .5)) < 2, s = 14; ground.face([[i * s, -6, j * s + s], [i * s + s, -6, j * s + s], [i * s + s, -6, j * s], [i * s, -6, j * s]], { uv: c ? [[64, 63.9], [127.9, 63.9], [127.9, 0], [64, 0]] : [[0, 127.9], [127, 127.9], [127, 96], [0, 96]] }); }
  const mast = new Mesh('para-raios', U, { at: [0, 30, 0] }); mast.lathe([[1.1, -6, { mat: M.claro }], [.8, 20, { mat: M.vermelho }], [.55, 44, { mat: M.branco }], [.12, 66, null]], 4);
  const tank = new Mesh('tanque', U, { at: [0, 0, 0] }); const pr = []; for (let k = 0; k <= 6; k++) { const a = -Math.PI / 2 + k * Math.PI / 6; pr.push([k % 6 ? 5 * Math.cos(a) : 0, 1 + 5 * Math.sin(a), { mat: k === 3 ? M.claro : M.branco }]); } tank.lathe(pr, 10); for (const a of [0, 1, 2, 3]) { const x = 4 * Math.cos(a * 1.571 + .78), z = 4 * Math.sin(a * 1.571 + .78); tank.box(x - .3, -6, z - .3, x + .3, 0, z + .3, { mat: M.aco, py: null, ny: null, px: { mat: M.aco }, nx: { mat: M.aco }, pz: { mat: M.aco }, nz: { mat: M.aco } }); }
  const hangar = new Mesh('hangar', 64, { atlas: 'pad', at: [0, 10, 0] }); const hg = tex(128, 64, 128, 64), wn = tex(192, 0, 64, 64); hangar.box(-26, -6, -14, 26, 26, 14, { pz: hg, nz: hg, px: wn, nx: wn, py: { mat: M.concreto }, ny: null }); hangar.box(28, -6, -9, 46, 6, 9, { pz: wn, nz: wn, px: wn, nx: null, py: { mat: M.concreto }, ny: null });
  return { base, tower, arms, ground, mast, tank, hangar };
}
export function station() {
  const m = new Mesh('estação', U, { atlas: 'iss', at: [0, 1, 0] }), skin = v => ({ wrap: [0, v + 31.9, 256, v] });
  const mod = (r, a, b, xf, cap = true) => { m.xf = xf; m.lathe([[0, a, { mat: M.escuro }], [r * .7, a, { mat: M.claro }], [r, a + .7, skin(64)], [r, b - .7, { mat: M.claro }], [r * .7, b, { mat: cap ? M.escuro : M.aco }], [0, b]], 8); m.xf = null; };
  const alongZ = (x, y) => p => [p[0] + x, p[2] * -1 + y, p[1]], alongX = (z, y) => p => [p[1], p[0] * -1 + y, p[2] + z];
  mod(2, -20, -12, alongZ(0, 0)); mod(2.1, -11.8, -4, alongZ(0, 0)); mod(2.1, -3.8, 5, alongZ(0, 0));
  mod(1.9, 2.2, 9.5, alongX(1, 0)); mod(1.9, -8, -2.2, alongX(1, 0)); mod(1.5, -5.5, -2, p => [p[0], p[1], p[2] - 8]);
  // docking port at z = 6
  m.xf = alongZ(0, 0); m.lathe([[.9, 5, { mat: M.aco }], [.9, 6, { mat: M.escuro }], [0, 6]], 8); m.xf = null;
  const tr = { uvr: [0, 96, 127.9, 127.9] }; for (let k = -4; k < 4; k++) m.box(k * 7, 3, -4.8, k * 7 + 7, 4.8, -3, { pz: tr, nz: tr, py: tr, ny: tr, px: k === 3 ? { mat: M.aco } : null, nx: k === -4 ? { mat: M.aco } : null });
  m.box(-.6, 1.9, -4.5, .6, 3, -3.3, { mat: M.aco });
  for (const s of [-1, 1]) for (let k = 0; k < 2; k++) m.both([[s * 9 - 1.6, 2.8, -5 - k * 6], [s * 9 + 1.6, 2.8, -5 - k * 6], [s * 9 + 1.6, 1.4, -11 - k * 6], [s * 9 - 1.6, 1.4, -11 - k * 6]].reverse(), { uv: [[128, 0], [191.9, 0], [191.9, 63.9], [128, 63.9]].reverse() });
  const wings = new Mesh('painéis', U, { atlas: 'iss', at: [0, 4, -4] });
  for (const x of [-24.5, -16.5, 16.5, 24.5]) for (const s of [-1, 1]) for (let k = 0; k < 2; k++) { const z0 = s * (1.6 + k * 8), z1 = s * (1.6 + k * 8 + 7.9); wings.both([[x - 2.7, 0, z0], [x + 2.7, 0, z0], [x + 2.7, 0, z1], [x - 2.7, 0, z1]], { uv: [[0, 0], [0, 63.9], [127.9, 63.9], [127.9, 0]] }); }
  return { iss: m, wings };
}
export const R_EARTH = 6371, H_ORBIT = 1100; // higher than the real 400 km: a rounder horizon
export function earth() {
  const { cols, rows, a0, a1, b, th } = EARTH, G = 8, rad = Math.PI / 180, tiles = [];
  const dir = (a, c) => [Math.sin(c * rad), Math.cos(c * rad) * Math.cos(a * rad), -Math.cos(c * rad) * Math.sin(a * rad)];
  for (let r = 0; r < rows; r++) for (let q = 0; q < cols; q++) {
    const m = new Mesh(`Terra ${q + 1}${'ab'[r]}`, 3, { col: q, atlas: 'earth' + (r * cols + q), planet: true, at: [0, 0, 0] });
    const A = i => a0 + (a1 - a0) * (q + i / G) / cols, B = j => -b + 2 * b * (r + j / G) / rows;
    for (let j = 0; j < G; j++) for (let i = 0; i < G; i++) {
      const p = [dir(A(i), B(j)), dir(A(i), B(j + 1)), dir(A(i + 1), B(j + 1)), dir(A(i + 1), B(j))].map(d => d.map(k => k * R_EARTH));
      const u = [i, i, i + 1, i + 1].map(k => k * 255.9 / G), v = [j, j + 1, j + 1, j].map(k => k * (th - .1) / G), n = dir(A(i + .5), B(j + .5));
      m.face(p, { n, uv: u.map((x, k) => [x, v[k]]) });
    }
    tiles.push(m);
  }
  // the air on the horizon: a ring round the disc the camera sees; its normals point out from the planet
  const D = R_EARTH + H_ORBIT, c = R_EARTH / D, y = R_EARTH * c, r0 = R_EARTH * Math.sqrt(1 - c * c), air = new Mesh('atmosfera', 3, { planet: true, at: [0, 0, 0] }), S = 48;
  for (let b = 0; b < 3; b++) for (let k = 0; k < S; k++) { const P = (f, k) => { const a = k * 2 * Math.PI / S; return [r0 * f * Math.sin(a), y * (1 + (f - 1) * c), r0 * f * Math.cos(a)]; }, f = [.97, 1.02, 1.045, 1.075], a = (k + .5) * 2 * Math.PI / S, s = Math.sqrt(1 - c * c); air.face([P(f[b], k), P(f[b], k + 1), P(f[b + 1], k + 1), P(f[b + 1], k)].reverse(), { mat: [M.atmosfera, M.brilho, M.verde][b], n: [s * Math.sin(a), c, s * Math.cos(a)] }); }
  return { tiles, air };
}
