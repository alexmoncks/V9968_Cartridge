// SPDX-License-Identifier: MIT
// Meshes in Geo3D's terms: convex quads (triangles repeat a vertex), one normal
// a face, one flat ramp or one texture rectangle a face.
export const MAT = { branco: 1, claro: 2, aco: 3, escuro: 4, laranja: 5, vermelho: 6, dourado: 7, painel: 8, concreto: 9, verde: 10, atmosfera: 11, fogoA: 12, fogoB: 13, brilho: 14 };
export class Mesh {
  constructor(name, unit, opt = {}) { Object.assign(this, { name, unit, v: [], f: [], key: new Map(), atlas: null, timp: false }, opt); }
  vert(x, y, z) {
    // Geo3D's vertices are 16-bit integers: 'unit' of them a metre
    const q = [x, y, z].map(a => Math.round(a * this.unit));
    if (q.some(a => Math.abs(a) > 32767)) throw new Error(`${this.name}: vertex out of 16 bits`);
    const k = q.join();
    if (!this.key.has(k)) { this.key.set(k, this.v.length); this.v.push(q); }
    return this.key.get(k);
  }
  // p: 3 or 4 points, counterclockwise seen from outside. o: {mat, uv, n, lv}
  face(p, o) {
    if (this.xf) p = p.map(this.xf);
    if (p.length === 3) { p = [...p, p[2]]; if (o.uv) o = { ...o, uv: [...o.uv, o.uv[2]] }; }
    const i = p.map(a => this.vert(...a));
    let n = o.n;
    if (!n) {
      const [a, b, c, d] = p, u = [0, 1, 2].map(k => c[k] - a[k]), w = [0, 1, 2].map(k => (d === c ? c[k] - b[k] : d[k] - b[k]));
      n = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]];
    }
    const l = Math.hypot(...n) || 1;
    this.f.push({ i, n: n.map(a => a / l), mat: o.mat || 1, uv: o.uv || null, lv: o.lv });
  }
  both(p, o) { this.face(p, o); this.face([...p].reverse(), { ...o, uv: o.uv && [...o.uv].reverse() }); }
  // surface of revolution round Y: prof = [[r, y, opt]...], opt of the band that starts there
  lathe(prof, seg, { x = 0, z = 0, phase = 0 } = {}) {
    const P = (r, y, k) => { const a = (k + phase) * 2 * Math.PI / seg; return [x + r * Math.sin(a), y, z + r * Math.cos(a)]; };
    for (let b = 0; b + 1 < prof.length; b++) {
      const [r0, y0, o] = prof[b], [r1, y1] = prof[b + 1];
      for (let k = 0; k < seg; k++) {
        const fo = { ...(typeof o === 'function' ? o(k) : o) };
        if (fo.wrap) { const [u0, v0, u1, v1] = fo.wrap, a = u0 + (u1 - u0) * k / seg, c = u0 + (u1 - u0) * (k + 1) / seg; fo.uv = [[a, v0], [c, v0], [c, v1], [a, v1]]; }
        const q = [P(r0, y0, k), P(r0, y0, k + 1), P(r1, y1, k + 1), P(r1, y1, k)];
        if (r0 < 1e-6) { fo.uv &&= [fo.uv[0], fo.uv[2], fo.uv[3]]; this.face([q[0], q[2], q[3]], fo); }
        else if (r1 < 1e-6) { fo.uv &&= [fo.uv[0], fo.uv[1], fo.uv[2]]; this.face([q[0], q[1], q[2]], fo); }
        else this.face(q, fo);
      }
    }
  }
  // axis-aligned box; o: options for all sides, or {px,nx,py,ny,pz,nz}
  box(x0, y0, z0, x1, y1, z1, o) {
    const s = k => o[k] === null ? null : (o[k] || (o.mat || o.uvr ? o : o.all));
    const put = (p, q) => { if (!q) return; const r = q.uvr; this.face(p, r ? { ...q, uv: [[r[0], r[3]], [r[2], r[3]], [r[2], r[1]], [r[0], r[1]]] } : q); };
    put([[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], s('pz'));
    put([[x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0]], s('nz'));
    put([[x1, y0, z1], [x1, y0, z0], [x1, y1, z0], [x1, y1, z1]], s('px'));
    put([[x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0]], s('nx'));
    put([[x0, y1, z1], [x1, y1, z1], [x1, y1, z0], [x0, y1, z0]], s('py'));
    put([[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1]], s('ny'));
  }
}
