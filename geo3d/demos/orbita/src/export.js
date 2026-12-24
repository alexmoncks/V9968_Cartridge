// SPDX-License-Identifier: MIT
// Turns the preview into what the ROM plays: models, texture banks, the text
// sheet and one list of operations a frame (see rom/orbita.asm for the format).
import { W, H, CX, CY } from './geo3d.js';
export const OP = { END: 0, MAT: 1, LIGHT: 2, FOCAL: 3, RUN: 4, SKY: 5, PAL: 6, SPR: 7, BLIT: 8, STARS: 9, RECT: 10, SAVE: 11, RAW: 12, MODEL: 13, BANK: 14, PACE: 16 };
const w16 = v => { v = Math.round(v); if (v < -32768 || v > 65535) throw new Error('16 bits: ' + v); return [v & 255, v >> 8 & 255]; };
const BANKS = { terra: { rocket: 1, pad: 2, smoke: 3 }, espaco: { rocket: 12, smoke: 13, iss: 11, earth0: 5, earth1: 6, earth2: 7, earth3: 8, earth4: 9, earth5: 10 } };
const PARTS = [[0, 1, 2, 3, 4, 5, 6, 7], [8, 9], [10]]; // acts with the same resident models

export function exportAll(E, { pace = [3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3] } = {}) {
  const { TL, PALS, base, stars, glyphs, aim, pitchOf, view, planetView, sortItems, palette, band, blits, transP, zoom, SKY0, STAR0, THREE } = E;
  const v3 = new THREE.Vector3(), m4 = new THREE.Matrix4(), log = [];
  // ---- resident models: a slot for every mesh of a part of the demo
  const parts = PARTS.map(acts => {
    const set = new Set(E.first.filter(m => acts.some(a => { for (let t = 0; t < TL.acts[a].d; t += .1) if (TL.acts[a].f(t).items.some(x => x.mesh === m)) return true; return false; }))); for (const a of acts) for (let t = 0; t < TL.acts[a].d; t += 1 / 30) for (const it of TL.acts[a].f(t).items) if (it.mesh) set.add(it.mesh);
    const slots = new Map(), verts = [], faces = [], uvs = [], objs = []; let nv = 0, nf = 0;
    const pal = TL.acts[acts[0]].pal;
    // the fire keeps its rings in BASE, with no light; its matrix is halved, so its vertices are doubled
    for (const m of set) {
      const k = m.fire ? 2 : 1, tex = m.atlas && BANKS[pal][m.atlas] ? BANKS[pal][m.atlas] : 0, st = tex ? base[m.atlas].stride : 0, a = [nv, nf];
      for (const v of m.v) verts.push(...v.flatMap(x => w16(x * k)));
      for (const f of m.f) {
        let i = [...f.i], uv = f.uv && tex ? f.uv.map(([u, v]) => [Math.min(255, Math.max(1, Math.round(u))), Math.min(st - 1, Math.max(1, Math.round(v)))]) : null;
        // clockwise for Geo3D; a triangle repeats its last vertex
        const tri = i[2] === i[3], o = tri ? [2, 1, 0, 0] : [3, 2, 1, 0]; i = o.map(k => i[k] + a[0]); if (uv) uv = o.map(k => uv[k]);
        faces.push(...i.map(x => x & 255), i.reduce((s, x, k) => s | (x >> 8) << (2 * k), 0), ...f.n.flatMap(x => w16(Math.max(-1, Math.min(1, x)) * 16384)), uv ? 128 : f.mat * 8 + (f.lv ?? 0));
        uvs.push(...(uv || [[0, 0], [0, 0], [0, 0], [0, 0]]).flat());
      }
      nv += m.v.length; nf += m.f.length; slots.set(m, objs.length);
      objs.push({ name: m.name, vfirst: a[0], nvert: m.v.length, ffirst: a[1], nface: m.f.length, bank: tex, stride: st, timp: m.timp ? 8 : 0, fire: !!m.fire });
    }
    if (nv > 1023 || nf > 1023) throw new Error(`part ${acts}: ${nv} vertices, ${nf} faces`);
    log.push(`atos ${acts.map(a => a + 1)}: ${nv} vértices, ${nf} faces, ${objs.length} objetos`);
    return { slots, objs, verts, faces, uvs, nv, nf };
  });
  {
    const [, B, C] = parts, gone = [...B.slots.keys()].filter(m => !C.slots.has(m)), slots = new Map(B.slots), objs = B.objs.map(o => ({ ...o })), verts = B.verts.slice(), faces = B.faces.slice(), uvs = B.uvs.slice(), chunks = [];
    for (const [m, i] of C.slots) { if (slots.has(m)) continue; const src = C.objs[i], k = gone.findIndex(g => g.v.length === m.v.length && g.f.length === m.f.length); if (k < 0) throw new Error('no room for ' + m.name); const g = gone.splice(k, 1)[0], j = slots.get(g), d = objs[j], dv = d.vfirst - src.vfirst; slots.delete(g); slots.set(m, j);
      for (let q = 0; q < src.nvert * 6; q++) verts[d.vfirst * 6 + q] = C.verts[src.vfirst * 6 + q];
      for (let f = 0; f < src.nface; f++) { const a = (src.ffirst + f) * 12, b = (d.ffirst + f) * 12; let hi = 0; for (let c = 0; c < 4; c++) { const v = (C.faces[a + c] | (C.faces[a + 4] >> (2 * c) & 3) << 8) + dv; faces[b + c] = v & 255; hi |= (v >> 8) << (2 * c); } faces[b + 4] = hi; for (let c = 5; c < 12; c++) faces[b + c] = C.faces[a + c]; for (let c = 0; c < 8; c++) uvs[(d.ffirst + f) * 8 + c] = C.uvs[(src.ffirst + f) * 8 + c]; }
      objs[j] = { ...src, vfirst: d.vfirst, ffirst: d.ffirst }; chunks.push(j); }
    parts[2] = { slots, objs, verts, faces, uvs, nv: B.nv, nf: B.nf, only: chunks }; log.push(`ato 11: troca ${chunks.length} objetos`);
  }
  // ---- text: every string once, on a sheet in bank 0 from row 512
  const sheet = new Uint8Array(256 * 512), where = new Map(); let sx = 0, sy = 0, sh = 0;
  const textAt = t => { const k = t.px + t.s; if (where.has(k)) return where.get(k); const g = glyphs(t); let x0 = 99, x1 = -999, y0 = 99, y1 = -999; for (const [x, y] of g) { x0 = Math.min(x0, x); x1 = Math.max(x1, x + 1); y0 = Math.min(y0, y); y1 = Math.max(y1, y + 1); }
    const w = x1 - x0 + 1, h = y1 - y0 + 1; if (sx + w > 256) { sx = 0; sy += sh; sh = 0; } if (sy + h > 512) throw new Error('text sheet full'); for (const [x, y] of g) sheet[(sy + y + 1 - y0) * 256 + sx + x + 1 - x0] = 1; for (const [x, y] of g) sheet[(sy + y - y0) * 256 + sx + x - x0] = 7;
    const r = { x: sx, y: 512 + sy, w, h, x0, y0 }; sx += w; sh = Math.max(sh, h); where.set(k, r); return r; };
  const wait = textAt({ s: 'CARREGANDO', px: 10 });
  const part0 = parts.map(p => p.objs.length);
  // ---- frames
  const frames = [], stat = {}; let part = -1, lastM = '', lastL = '', lastF = '', pal = Array.from({ length: 256 }, () => [-1, 0, 0]);
  const add = (o, op, ...b) => { o.push(op, ...b); stat[op] = (stat[op] || 0) + 1 + b.length; };
  // pace[act]: vertical blanks a picture, 2 = 30 and 3 = 20 a second
  const times = TL.acts.flatMap((a, i) => Array.from({ length: Math.round(a.d * 60 / pace[i]) }, (_, k) => a.t0 + k * pace[i] / 60 + .0005)), N = times.length; let lastP = 0;
  for (let n = 0; n < N; n++) {
    const T = times[n], [i, t] = TL.at(T), act = TL.acts[i], sc = act.f(t), p = transP(act, t), o = [], frame = { ops: [], act: i, T };
    const cut = n && TL.at(times[n - 1])[0] !== i; if (pace[i] !== lastP) { const c = []; add(c, OP.PACE, lastP = pace[i]); frame.ops.push(c); }
    if (cut && act.trans && act.trans !== 'nuvem') { const c = []; add(c, OP.SAVE); frame.ops.push(c); }
    const np = PARTS.findIndex(a => a.includes(i)); if (np !== part) { part = np; const c = []; add(c, OP.MODEL, part); frame.ops.push(c); lastM = lastL = lastF = ''; }
    const { slots, objs } = parts[part], F = aim(sc.cam), pitch = pitchOf(sc.cam), L = new THREE.Vector3(...sc.light.dir).normalize().transformDirection(view);
    const op = (...a) => { const c = []; add(c, ...a); frame.ops.push(c); };
    { const c = []; let y = 0; const col = y => SKY0 + band(pitch + Math.atan((CY - y - .5) / F) * 180 / Math.PI); while (y < H) { const k = col(y); let e = y + 1; while (e < H && col(e) === k) e++; c.push(e - y, k); y = e; } op(OP.SKY, c.length / 2, ...c); }
    if (sc.sky.stars > .05) { const c = []; for (const [x, y, z, k] of stars) { if (y < 0 && act.pal !== 'espaco') continue; v3.set(x, y, z).transformDirection(view); if (v3.z > -.05) continue; const X = Math.round(CX - F * v3.x / v3.z), Y = Math.round(CY + F * v3.y / v3.z); if (X >= 0 && Y >= 0 && X < W && Y < H) c.push(X, Y, STAR0 + k); } if (c.length) op(OP.STARS, c.length / 3, ...c); }
    const f = Math.round(F); if (lastF !== f) { op(OP.FOCAL, ...w16(f)); lastF = f; }
    // what moves as one piece goes in one RUN: neighbours in the model RAM, same matrix, same texture bank
    const items = [], taken = new Set(); for (const it of sc.items) {
      if (taken.has(it)) continue; if (!it.mesh || it.mesh.fire || it.planet) { items.push(it); continue; }
      let s = slots.get(it.mesh), g = [s], u = it.mesh.unit; const ob = objs[s], like = q => sc.items.find(x => !taken.has(x) && x !== it && x.mesh === q && !x.planet && (x.layer ?? 0) === (it.layer ?? 0) && x.m.elements.every((e, k) => Math.abs(e - it.m.elements[k]) < 1e-9)), at = k => [...slots].find(([, v]) => v === k)?.[0]; let bank = ob.bank;
      for (const d of [1, -1]) for (let k = s + d; k >= 0 && k < part0[part]; k += d) { const q = at(k), o = objs[k]; if (!q || q.unit !== u || q.fire || o.timp !== ob.timp || (o.bank && bank && o.bank !== bank)) break; const x = like(q); if (!x) break; bank ||= o.bank; taken.add(x); g.push(k); }
      if (g.length === 1) { items.push(it); continue; } g.sort((a, b) => a - b); const key = 'g' + g; let j = slots.get(key);
      if (j === undefined) { const os = g.map(k => objs[k]); j = objs.length; slots.set(key, j); objs.push({ name: os.map(o => o.name).join(' + '), vfirst: os[0].vfirst, nvert: os.reduce((a, o) => a + o.nvert, 0), ffirst: os[0].ffirst, nface: os.reduce((a, o) => a + o.nface, 0), bank, stride: os.find(o => o.bank)?.stride || 0, timp: ob.timp, fire: false }); }
      items.push({ ...it, slot: j }); }
    for (const it of sortItems(items)) {
      if (it.mesh) {
        m4.multiplyMatrices(it.planet ? planetView : view, it.m); const e = m4.elements, s = it.slot ?? slots.get(it.mesh), ob = objs[s], u = it.mesh.unit, k = ob.fire ? .5 : 1;
        const tz = Math.round(-e[14] * u); if (Math.max(Math.abs(e[12] * u), Math.abs(e[13] * u), Math.abs(tz)) > 32767) { stat.far = (stat.far || 0) + 1; continue; }
        const M = [e[0], e[4], e[8], e[1], e[5], e[9], -e[2], -e[6], -e[10]].flatMap(x => w16(Math.max(-32767, Math.min(32767, x * k * 16384)))), l = ob.fire ? [0, 0, 0, 0, 0, 0] : [L.x, L.y, -L.z].flatMap(x => w16(x * 16384));
        if (lastL !== l.join()) { op(OP.LIGHT, ...l); lastL = l.join(); } if (lastM !== M.join()) { op(OP.MAT, ...M); lastM = M.join(); }
        op(OP.RUN, s, ...w16(e[12] * u), ...w16(e[13] * u), ...w16(tz)); continue;
      }
      v3.copy(it.pos).applyMatrix4(view); if (v3.z > -.3) continue; const s = it.size * F / -v3.z; if (s > 120) continue; const q = Math.round(s); if (q < 1) continue;
      const [U, V, w, h] = it.sprite, x0 = Math.round(CX - F * v3.x / v3.z - q / 2), y0 = Math.round(CY + F * v3.y / v3.z - q / 2), a = Math.max(0, x0), b = Math.min(W, x0 + q), c = Math.max(0, y0), d = Math.min(H, y0 + q); if (a >= b || c >= d) continue;
      const st = Math.round(w * 256 / q), hh = d; if (c >= hh) continue;
      op(OP.SPR, BANKS[act.pal].smoke, U + ((a - x0) * st >> 8), V + ((c - y0) * st >> 8), a, c, b - a, hh - c, ...w16(st));
    }
    if (p < 1) {
      for (const [x, y, w, h, dx, dy] of blits(act.trans, p)) op(OP.RECT, x, y, w & 255, h, dx, dy);
      if (act.trans === 'zoom') { const z = zoom(p), c = Math.cos(z.a) / z.s, s = Math.sin(z.a) / z.s; // only the box the turned page covers
        const r = z.s * Math.hypot(CX, CY), X0 = Math.max(0, Math.floor(CX - r)), X1 = Math.min(W, Math.ceil(CX + r)), Y0 = Math.max(0, Math.floor(CY - r)), Y1 = Math.min(H, Math.ceil(CY + r));
        if (Math.max(Math.abs(c), Math.abs(s)) < 120 && X1 - X0 > 2 && Y1 - Y0 > 2) { const u = CX + (X0 - CX) * c + (Y0 - CY) * s, v = CY - (X0 - CX) * s + (Y0 - CY) * c; if (Math.abs(u) < 2000 && Math.abs(v) < 2000) op(OP.RAW, ...w16(Math.floor(u) & 0xFFF), ...w16(Math.floor(v) & 0x1FFF), ...w16(X0), Y0, ...w16(X1 - X0), ...w16(Y1 - Y0), ...w16(c * 256), ...w16(-s * 256)); } }
    }
    for (const x of sc.text) { const g = textAt(x), X = x.x + g.x0, Y = x.y + g.y0; if (X < 0 || Y < 0 || X + g.w > 256 || Y + g.h > 212) throw new Error('text off screen: ' + x.s); op(OP.BLIT, g.x, ...w16(g.y), X, Y, g.w & 255, g.h); }
    // the palette of this picture, written when it is shown
    if (act.trans === 'nuvem' && p < 1) sc.fade = { k: 1 - p, c: [236, 242, 250] };
    const np2 = []; palette(np2, sc, act, T); let k = 0; const diff = q => np2[q].some((x, j) => x !== pal[q][j]), pc = [];
    // the slow colours (the sun on the materials) wait for their turn: one in eight frames
    const want = Array.from({ length: 256 }, (_, q) => diff(q) && (cut || sc.fade?.k > 0 || (act.trans === 'nuvem' && p < 1.1) || (q >= 96 && q < 128) || (n + (q >> 3)) % 8 === 0));
    while (k < 256) { if (!want[k]) { k++; continue; } let e = k + 1, last = k; while (e < 256 && e - last < 2) { if (want[e]) last = e; e++; } const c = []; for (let q = k; q <= last; q++) { c.push(...np2[q]); pal[q] = np2[q]; } pc.push([k, last - k + 1, c]); k = last + 1; }
    frame.pal = pc.map(([a, n, c]) => { const r = []; add(r, OP.PAL, a, n & 255, ...c); return r; }); stat[0] = (stat[0] || 0) + 1;
    frames.push(frame);
  }
  const atlas = {}; for (const pn of ['terra', 'espaco']) for (const [n, b] of Object.entries(BANKS[pn])) { const a = PALS[pn].atlas[n]; atlas[b] = { name: `${n} (${pn})`, rows: base[n].levels === 1 ? a.stride : a.stride * 7, data: a.data.subarray(0, 256 * (base[n].levels === 1 ? a.stride : a.stride * 7)) }; }
  return { wait, frames, parts: parts.map(({ slots, ...p }) => p), atlas, sheet, sheetRows: sy + sh, stat, log };
}
