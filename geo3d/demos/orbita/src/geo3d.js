// SPDX-License-Identifier: MIT
// What the V9968 + Geo3D v2.0 would paint, in SCREEN 8 with EPAL = 1: a byte a
// dot, an index in a palette of 256 out of 32768 colours. It follows the
// engine's rules (16-bit vertices, faces that cross the near plane dropped,
// 7 light levels, painter's order by the sum of Z, affine texture rows) but
// not its rounding: it is a preview, the bit-exact model is geo3d/sim.
export const W = 256, H = 212, CX = 128, CY = 106;
// clocks of 85.9 MHz measured on HRA!'s vdp_command.v (v0.99.16), SCREEN 8, high speed
const VDP = 85.909e3, ENG = 42.95e3; // clocks a millisecond
export const COST = { span: 13, fill: 4.03, tex: 15.3, texSpan: 11, copy: 9.5, vert: 49, face: 60, row: 40 };
export class Geo3D {
  constructor() { this.fb = new Uint8Array(W * H); this.pal = Array.from({ length: 256 }, () => [0, 0, 0]); this.reset(); }
  reset() { this.s = { runs: 0, verts: 0, faces: 0, drawn: 0, fillPx: 0, texPx: 0, skyPx: 0, sprPx: 0, near: 0, sat: 0, vdp: 0, eng: 0 }; }
  get ms() { return this.s.vdp / VDP + this.s.eng / ENG; }
  // the background: HMMV bands, one colour a row
  sky(rowColor) {
    for (let y = 0; y < H; y++) this.fb.fill(rowColor(y), y * W, y * W + W);
    this.s.skyPx += W * H; this.s.vdp += W * H * 4.0;
  }
  dot(x, y, c) { if (x >= 0 && y >= 0 && x < W && y < H) { this.fb[y * W + x] = c; this.s.vdp += 40; this.s.eng += 90; } }
  // one RUN. m: model to camera (column-major, as three.js; the camera looks at -Z), F: focal length
  run(mesh, m, F, light, atlas) {
    const s = this.s, u = mesh.unit, n = mesh.v.length, near = 0.05;
    s.runs++; s.verts += n; s.faces += mesh.f.length; s.eng += n * COST.vert + mesh.f.length * COST.face;
    const px = new Int32Array(n), py = new Int32Array(n), pz = new Float32Array(n), ok = new Uint8Array(n);
    for (let i = 0; i < n; i++) {
      const [a, b, c] = mesh.v[i], x = a / u, y = b / u, z = c / u;
      const X = m[0] * x + m[4] * y + m[8] * z + m[12], Y = m[1] * x + m[5] * y + m[9] * z + m[13], Z = -(m[2] * x + m[6] * y + m[10] * z + m[14]);
      pz[i] = Z;
      if (Z * u > 32767) s.sat++;
      if (Z < near) continue;
      const sx = CX + F * X / Z, sy = CY - F * Y / Z;
      if (Math.abs(sx) > 32000 || Math.abs(sy) > 32000) continue;
      px[i] = Math.round(sx); py[i] = Math.round(sy); ok[i] = 1;
    }
    const L = [0, 1, 2].map(k => m[k * 4] * light[0] + m[k * 4 + 1] * light[1] + m[k * 4 + 2] * light[2]);
    const vis = [];
    for (const f of mesh.f) {
      const [a, b, c, d] = f.i;
      if (!(ok[a] && ok[b] && ok[c] && ok[d])) { s.near++; continue; }
      // the engine tests I0, I1, I2
      if ((px[b] - px[a]) * (py[c] - py[a]) - (px[c] - px[a]) * (py[b] - py[a]) >= 0) continue;
      const lv = f.lv ?? Math.min(6, Math.floor(7 * Math.max(0, L[0] * f.n[0] + L[1] * f.n[1] + L[2] * f.n[2])));
      vis.push([pz[a] + pz[b] + pz[c] + pz[d], f, lv]);
    }
    vis.sort((p, q) => q[0] - p[0]);
    for (const [, f, lv] of vis) this.paint(f, lv, px, py, atlas, mesh.timp);
    s.drawn += vis.length;
  }
  paint(f, lv, px, py, atlas, timp) {
    const I = f.i, s = this.s, fb = this.fb, tex = f.uv && atlas;
    let y0 = 1e9, y1 = -1e9;
    for (const i of I) { y0 = Math.min(y0, py[i]); y1 = Math.max(y1, py[i]); }
    y0 = Math.max(0, y0); y1 = Math.min(H - 1, y1);
    const col = f.mat * 8 + lv;
    for (let y = y0; y <= y1; y++) {
      let l = 1e9, r = -1e9, lu, lv0, ru, rv;
      for (let e = 0; e < 4; e++) {
        const a = I[e], b = I[(e + 1) & 3], ya = py[a], yb = py[b];
        if (a === b || (ya < y && yb < y) || (ya > y && yb > y)) continue;
        const put = (x, t) => {
          let U, V;
          if (tex) { const p = f.uv[e], q = f.uv[(e + 1) & 3]; U = p[0] + (q[0] - p[0]) * t; V = p[1] + (q[1] - p[1]) * t; }
          if (x < l) { l = x; lu = U; lv0 = V; }
          if (x > r) { r = x; ru = U; rv = V; }
        };
        if (ya === yb) { put(px[a], 0); put(px[b], 1); } else { const t = (y - ya) / (yb - ya); put(Math.round(px[a] + (px[b] - px[a]) * t), t); }
      }
      if (r < l) continue;
      const w = r - l + 1, a = Math.max(0, l), b = Math.min(W - 1, r);
      if (b < a) continue;
      const cnt = b - a + 1; s.eng += COST.row;
      if (!tex) { fb.fill(col, y * W + a, y * W + b + 1); s.fillPx += cnt; s.vdp += COST.span + cnt * COST.fill; continue; }
      const du = (ru - lu) / w, dv = (rv - lv0) / w; let U = lu + du * (a - l), V = lv0 + dv * (a - l);
      const T = atlas.data, base = lv * atlas.stride;
      for (let x = a, o = y * W + a; x <= b; x++, o++, U += du, V += dv) {
        const c = T[((base + Math.min(atlas.stride - 1, V | 0)) << 8) | Math.min(255, U | 0)];
        if (c || !timp) fb[o] = c;
      }
      s.texPx += cnt; s.vdp += COST.texSpan + cnt * COST.tex;
    }
  }
  // a scaled 2D picture: one LRMM with NY rows and TIMP, issued by the Z80
  sprite(atlas, [u, v, w, h], cx, cy, size) {
    const n = Math.round(size); if (n < 1) return;
    const x0 = Math.round(cx - n / 2), y0 = Math.round(cy - n / 2), T = atlas.data;
    const a = Math.max(0, x0), b = Math.min(W, x0 + n), c = Math.max(0, y0), d = Math.min(H, y0 + n);
    if (a >= b || c >= d) return;
    for (let y = c; y < d; y++) {
      const V = (v + ((y - y0) * h / n | 0)) << 8;
      for (let x = a; x < b; x++) { const k = T[V | (u + ((x - x0) * w / n | 0))]; if (k) this.fb[y * W + x] = k; }
    }
    const px = (b - a) * (d - c); this.s.sprPx += px; this.s.vdp += px * COST.tex + 60; this.s.eng += 600;
  }
  toImage(img) {
    const lut = this.lut ||= new Uint32Array(256), d = new Uint32Array(img.data.buffer);
    for (let i = 0; i < 256; i++) { const [r, g, b] = this.pal[i]; lut[i] = 0xFF000000 | ((b << 3 | b >> 2) << 16) | ((g << 3 | g >> 2) << 8) | (r << 3 | r >> 2); }
    for (let i = 0; i < d.length; i++) d[i] = lut[this.fb[i]];
  }
}
