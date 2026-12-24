// SPDX-License-Identifier: MIT
import * as THREE from 'three';
import { Geo3D, W, H, CX, CY, COST } from './geo3d.js';
import { rocketAtlas, padAtlas, smokeAtlas, issAtlas, earthTiles, quantise, EARTH } from './textures.js';
import { rocket, pad, station, earth, R_EARTH, H_ORBIT } from './models.js';
import { makeTimeline, blits, TRANS } from './timeline.js';
import { exportAll } from './export.js';
const $ = id => document.getElementById(id), rad = Math.PI / 180, clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));

// ---------------------------------------------------------------- data
const R = rocket(), P = pad(), I = station(), E = { ...earth(), a0: EARTH.a0, a1: EARTH.a1 }, TL = makeTimeline(R, P, I, E);
const base = { rocket: rocketAtlas(), pad: padAtlas(), smoke: smokeAtlas(), iss: issAtlas() }, globe = earthTiles();
globe.tiles.forEach((a, i) => { base['earth' + i] = a; });
// flat materials in RGB; three of them change meaning in space (the air)
const FLAT = { terra: [[250, 250, 250], [236, 236, 232], [196, 200, 206], [120, 126, 136], [70, 74, 84], [214, 112, 40], [196, 46, 30], [214, 164, 62], [40, 60, 130], [150, 146, 138], [92, 122, 58], [90, 150, 230]], };
FLAT.espaco = FLAT.terra.slice(); FLAT.espaco[10] = [10, 30, 92]; FLAT.espaco[11] = [150, 206, 255]; const AIR2 = [44, 104, 214];
const TEX0 = 128, TEXN = 96, SKY0 = 224, STAR0 = 120, PALS = {
  terra: quantiseSet(['rocket', 'pad', 'smoke', 'iss'], .4), espaco: quantiseSet(['rocket', 'iss', 'smoke', ...globe.tiles.map((_, i) => 'earth' + i)], .3) };
function quantiseSet(names, amb) { const q = quantise(names.map(n => base[n]), TEX0, TEXN, amb); return { tex: q.pal, atlas: Object.fromEntries(names.map((n, i) => [n, q.atlases[i]])) }; }
const stars = Array.from({ length: 230 }, (_, i) => { const h = n => { const s = Math.sin(n * 91.7 + i * 47.3) * 9631.7; return s - Math.floor(s); }, z = h(1) * 2 - 1, a = h(2) * 6.283, r = Math.sqrt(1 - z * z); return [r * Math.cos(a), z, r * Math.sin(a), i & 7]; });

// the sky: a colour for an elevation in degrees; 20 bands above the horizon, 12 below
const lerp3 = (a, b, t) => a.map((x, i) => x + (b[i] - x) * t);
const skyAt = (c, e) => e >= 0 ? (e < 24 ? lerp3(c[2], c[1], Math.pow(e / 24, .7)) : lerp3(c[1], c[0], clamp((e - 24) / 46))) : lerp3(c[3], c[4], clamp(-e / 26));
const bandUp = i => 70 * Math.pow(i / 20, 1.7), bandDn = i => -30 * Math.pow(i / 12, 1.6);
const band = e => e >= 0 ? Math.min(19, Math.floor(20 * Math.pow(e / 70, 1 / 1.7))) : 20 + Math.min(11, Math.floor(12 * Math.pow(-e / 30, 1 / 1.6)));

// the 256 colours of this moment
const fire = l => [[96, 18, 8], [170, 38, 10], [226, 82, 14], [250, 134, 26], [255, 186, 62], [255, 226, 130], [255, 250, 220]][l];
function palette(out, sc, act, t) {
  const L = sc.light, f = sc.fade, set = (i, c) => { const k = f && f.k > 0 ? f.k : 0; out[i] = c.map((x, j) => clamp(Math.round((x + ((k ? f.c[j] : 0) - x) * k) / 8.226), 0, 31)); };
  set(0, [0, 0, 0]); for (let i = 1; i < 8; i++) set(i, [[8, 10, 18], [90, 96, 110], [150, 158, 172], [255, 206, 92], [120, 190, 255], [220, 226, 236], [255, 255, 255]][i - 1]);
  const mats = FLAT[act.pal];
  for (let m = 1; m < 15; m++) for (let l = 0; l < 8; l++) {
    const lv = Math.min(l, 6); let c;
    if (m === 12 || m === 13) { const j = clamp(lv + 1.1 * Math.sin(t * 38 + (m === 13 ? 2.1 : 0) - lv * 1.5) * (lv < 6 ? 1 : .3), 0, 6), a = Math.floor(j); c = lerp3(fire(a), fire(Math.min(6, a + 1)), j - a); }
    else { c = (m === 14 ? (act.pal === 'espaco' ? AIR2 : [255, 220, 140]) : mats[m]); const air = act.pal === 'espaco' && (m === 10 || m === 11 || m === 14), k = lv / 6; c = air ? c.map(x => x * [.05, .3, .58, .78, .9, .97, 1][lv]) : c.map((x, j) => x * Math.min(1.08, L.amb[j] / 255 + L.sun[j] / 255 * k * .88)); }
    set(m * 8 + l, c);
  }
  for (let i = 0; i < 8; i++) { const k = sc.sky.stars * (.45 + .55 * Math.abs(Math.sin(t * (1 + i * .37) + i * 1.9))) * (i & 1 ? 1 : .7); set(STAR0 + i, lerp3(sc.sky.c[0], [235, 240, 255], k)); }
  const tx = PALS[act.pal].tex, tint = act.pal === 'terra' ? L.sun.map((s, j) => .55 + .45 * s / 255) : [1, 1, 1];
  tx.forEach((c, i) => set(TEX0 + i, c.map((x, j) => x * 8.226 * tint[j])));
  for (let i = 0; i < 20; i++) set(SKY0 + i, skyAt(sc.sky.c, (bandUp(i) + bandUp(i + 1)) / 2));
  for (let i = 0; i < 12; i++) set(SKY0 + 20 + i, skyAt(sc.sky.c, (bandDn(i) + bandDn(i + 1)) / 2));
}

// ---------------------------------------------------------------- text: one bitmap for both
const textCache = new Map();
function glyphs({ s, px }) {
  const k = px + s; if (textCache.has(k)) return textCache.get(k);
  const c = document.createElement('canvas'); c.width = 256; c.height = px * 2 | 0; const g = c.getContext('2d', { willReadFrequently: true });
  g.font = `${px > 13 ? 900 : 700} ${px}px Arial, "Liberation Sans", sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillStyle = '#fff'; g.fillText(s, 128, c.height / 2, 250);
  const d = g.getImageData(0, 0, 256, c.height).data, o = []; for (let i = 0; i < 256 * c.height; i++) if (d[i * 4 + 3] > 118) o.push([i % 256 - 128, (i / 256 | 0) - (c.height >> 1)]);
  if (textCache.size > 400) textCache.clear(); textCache.set(k, o); return o;
}
const drawText = (list, put) => { for (const t of list) { const g = glyphs(t); for (const [x, y] of g) put(t.x + x + 1, t.y + y + 1, 1); for (const [x, y] of g) put(t.x + x, t.y + y, 7); } };

// ---------------------------------------------------------------- camera
const eye = new THREE.PerspectiveCamera(50, W / H, .1, 4000), view = new THREE.Matrix4(), planetView = new THREE.Matrix4(), down = new THREE.Matrix4().makeTranslation(0, -(R_EARTH + H_ORBIT), 0);
function aim(c) { eye.position.copy(c.pos); eye.up.set(0, 1, 0); eye.lookAt(c.target); eye.fov = c.fov; eye.updateProjectionMatrix(); eye.updateMatrixWorld(true); view.copy(eye.matrixWorld).invert(); planetView.copy(view).setPosition(0, 0, 0).multiply(down); return CY / Math.tan(c.fov * rad / 2); }
const pitchOf = c => Math.asin(c.target.clone().sub(c.pos).normalize().y) / rad;
const v3 = new THREE.Vector3(), m4 = new THREE.Matrix4();

// ---------------------------------------------------------------- Geo3D
function sortItems(items) {
  return items.map((it, i) => { const l = it.layer ?? 0; if (it.mesh) { const a = it.mesh.at || [0, 0, 0]; v3.set(...a).applyMatrix4(it.m); if (!it.planet) v3.applyMatrix4(view); } else v3.copy(it.pos).applyMatrix4(view); return { it, l: Math.round(l * 10), d: -v3.z, i }; }).sort((a, b) => a.l - b.l || b.d - a.d || a.i - b.i).map(x => x.it);
}
function geoScene(g, sc, act, t) {
  const F = aim(sc.cam), pitch = pitchOf(sc.cam), at = PALS[act.pal].atlas, L = new THREE.Vector3(...sc.light.dir).normalize().transformDirection(view), lit = [L.x, L.y, L.z];
  g.sky(y => SKY0 + band(pitch + Math.atan((CY - y - .5) / F) / rad));
  if (sc.sky.stars > .05) for (const [x, y, z, k] of stars) { if (y < 0 && act.pal !== 'espaco') continue; v3.set(x, y, z).transformDirection(view); if (v3.z > -.05) continue; g.dot(Math.round(CX - F * v3.x / v3.z), Math.round(CY + F * v3.y / v3.z), STAR0 + k); }
  for (const it of sortItems(sc.items)) {
    if (it.mesh) { m4.multiplyMatrices(it.planet ? planetView : view, it.m); g.run(it.mesh, m4.elements, F, lit, at[it.mesh.atlas]); continue; }
    v3.copy(it.pos).applyMatrix4(view); if (v3.z > -.3) continue; const s = it.size * F / -v3.z; if (s > 120) continue; g.sprite(at.smoke, it.sprite, CX - F * v3.x / v3.z, CY + F * v3.y / v3.z, s);
  }
}
const geo = new Geo3D(), prevFb = new Uint8Array(W * H); let prevKey = null, lastFrames = {};
function geoFrame(T) {
  const [i, t] = TL.at(T), act = TL.acts[i], sc = act.f(t); geo.reset(); geoScene(geo, sc, act, t); const p = transP(act, t);
  if (p < 1) {
    if (prevKey !== i) { const keep = geo.fb.slice(), st = { ...geo.s }, a = TL.acts[(i + TL.acts.length - 1) % TL.acts.length], s2 = a.f(a.d - .02); geoScene(geo, s2, a, a.d); drawText(s2.text, (x, y, c) => { if (x >= 0 && x < W && y >= 0 && y < H) geo.fb[y * W + x] = c; }); prevFb.set(geo.fb); geo.fb.set(keep); geo.s = st; prevKey = i; aim(sc.cam); }
    for (const [sx, sy, w, h, dx, dy] of blits(act.trans, p)) { for (let y = 0; y < h; y++) geo.fb.set(prevFb.subarray((sy + y) * W + sx, (sy + y) * W + sx + w), (dy + y) * W + dx); geo.s.vdp += w * h * COST.copy; geo.s.copyPx = (geo.s.copyPx || 0) + w * h; }
    if (act.trans === 'zoom') { const z = zoom(p), c = Math.cos(z.a) / z.s, s = Math.sin(z.a) / z.s; let n = 0; for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) { const u = Math.floor(CX + (x - CX) * c + (y - CY) * s), v = Math.floor(CY - (x - CX) * s + (y - CY) * c); if (u >= 0 && v >= 0 && u < W && v < H) { geo.fb[y * W + x] = prevFb[v * W + u]; n++; } } geo.s.vdp += n * COST.tex; geo.s.copyPx = n; }
  }
  drawText(sc.text, (x, y, c) => { if (x >= 0 && x < W && y >= 0 && y < H) { geo.fb[y * W + x] = c; geo.s.sprPx++; geo.s.vdp += COST.tex; } });
  if (act.trans === 'nuvem' && p < 1) sc.fade = { k: 1 - p, c: [236, 242, 250] };
  palette(geo.pal, sc, act, T); return { i, t, act, sc };
}
const transP = (a, t) => a.trans ? clamp(t / TRANS[a.trans]) : 1, zoom = p => { const e = p * p; return { s: Math.max(.004, 1 - e), a: e * 5.2 }; };

// ---------------------------------------------------------------- three.js
let gl = null;
function initThree() {
  const r = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true }); r.setSize(1024, 848, false); r.autoClear = false;
  const o = { r, scene: new THREE.Scene(), far: new THREE.Scene(), pool: new Map(), sprites: [], cam2: new THREE.PerspectiveCamera(50, W / H, 100, 40000) };
  o.sun = new THREE.DirectionalLight(0xffffff, 1); o.amb = new THREE.AmbientLight(0xffffff, 1); o.scene.add(o.sun, o.sun.target, o.amb);
  const tex = (c, near) => { const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8; t.magFilter = near ? THREE.NearestFilter : THREE.LinearFilter; return t; };
  o.maps = Object.fromEntries(['rocket', 'pad', 'smoke', 'iss'].map(n => [n, tex(base[n].canvas, n !== 'smoke')])); o.day = tex(globe.day); o.night = tex(globe.night);
  o.earth = new THREE.ShaderMaterial({ uniforms: { day: { value: o.day }, night: { value: o.night }, sun: { value: new THREE.Vector3() } }, vertexShader: 'varying vec2 vUv; varying vec3 n; void main(){ vUv=uv; n=normalize(mat3(modelMatrix)*position); gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }', fragmentShader: 'uniform sampler2D day,night; uniform vec3 sun; varying vec2 vUv; varying vec3 n; void main(){ float d=dot(normalize(n),sun); vec3 c=texture2D(day,vUv).rgb*(.02+max(d,0.)*1.05)+texture2D(night,vUv).rgb*smoothstep(.12,-.12,d); gl_FragColor=linearToOutputTexel(vec4(c,1.)); }' });
  o.skyC = document.createElement('canvas'); o.skyC.width = 4; o.skyC.height = 424; o.skyG = o.skyC.getContext('2d'); o.skyT = tex(o.skyC); o.far.background = o.skyT;
  const pg = new THREE.BufferGeometry(); pg.setAttribute('position', new THREE.Float32BufferAttribute(stars.flatMap(s => s.slice(0, 3).map(x => x * 9000)), 3)); o.stars = new THREE.Points(pg, new THREE.PointsMaterial({ color: 0xffffff, size: 2.4, sizeAttenuation: false, transparent: true, depthWrite: false })); o.stars.renderOrder = -1; o.far.add(o.stars);
  return o;
}
const srgb = c => new THREE.Color().setRGB(c[0] / 255, c[1] / 255, c[2] / 255, THREE.SRGBColorSpace);
function threeMesh(o, mesh) {
  const pos = [], nor = [], uv = [], col = [], groups = [[], [], []];
  for (const f of mesh.f) groups[f.lv !== undefined ? 2 : f.uv && mesh.atlas ? 0 : 1].push(f);
  const g = new THREE.BufferGeometry(); let n = 0, a = base[mesh.atlas];
  groups.forEach((G, k) => { const s = n; for (const f of G) for (const q of [0, 1, 2, 0, 2, 3]) { pos.push(...mesh.v[f.i[q]].map(x => x / mesh.unit)); nor.push(...f.n); const w = f.uv ? f.uv[q] : [0, 0]; if (mesh.planet && f.uv) { const id = +mesh.atlas.slice(5), c = id % 3, r = id / 3 | 0; uv.push((c + w[0] / 256) / 3, 1 - (r + w[1] / 146) / 2); } else uv.push(w[0] / 256, a ? 1 - w[1] / a.stride : 0); const c = f.lv !== undefined ? srgb(fire(f.lv)) : srgb(mesh.planet && !f.uv ? (f.mat === 11 ? [120, 190, 255] : f.mat === 14 ? AIR2 : [8, 26, 84]) : (FLAT.terra[f.mat] || [255, 255, 255])); col.push(c.r, c.g, c.b); n++; } if (n > s) g.addGroup(s, n - s, k); });
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(nor, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  const lam = { vertexColors: true }; const mats = mesh.planet && mesh.atlas ? [o.earth] : [new THREE.MeshLambertMaterial({ map: o.maps[mesh.atlas] || null, alphaTest: mesh.timp ? .5 : 0 }), mesh.planet ? new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide }) : new THREE.MeshLambertMaterial(lam), new THREE.MeshBasicMaterial({ vertexColors: true, transparent: true, opacity: .92 })];
  return [g, mats];
}
function threeFrame(ctx, sc, act, i, t, T) {
  const o = gl ||= initThree(); aim(sc.cam); const L = sc.light, F = CY / Math.tan(sc.cam.fov * rad / 2), pitch = pitchOf(sc.cam), S = new THREE.Vector3(...L.dir).normalize();
  o.sun.position.copy(S).multiplyScalar(100); o.sun.color.copy(srgb(L.sun)); o.sun.intensity = 3; o.amb.color.copy(srgb(L.amb)); o.amb.intensity = 5; o.earth.uniforms.sun.value.copy(S);
  for (let y = 0; y < 424; y++) { const c = skyAt(sc.sky.c, pitch + Math.atan((CY - y / 2) / F) / rad); o.skyG.fillStyle = `rgb(${c.map(Math.round)})`; o.skyG.fillRect(0, y, 4, 1); } o.skyT.needsUpdate = true;
  o.stars.material.opacity = sc.sky.stars; o.stars.visible = sc.sky.stars > .05;
  for (const l of o.pool.values()) for (const m of l) m.visible = false; const used = new Map(); let ns = 0; for (const s of o.sprites) s.visible = false;
  if (!o.sun2) { o.sun2 = o.sun.clone(); o.far.add(o.sun2, new THREE.AmbientLight(0xffffff, .06)); } o.sun2.position.copy(S).multiplyScalar(9000); o.sun2.intensity = 3;
  for (const it of sc.items) {
    if (it.mesh) { const k = used.get(it.mesh) || 0; used.set(it.mesh, k + 1); let l = o.pool.get(it.mesh); if (!l) o.pool.set(it.mesh, l = []); if (!l[k]) { const [g, m] = l[0] ? [l[0].geometry, l[0].material] : threeMesh(o, it.mesh); l[k] = new THREE.Mesh(g, m); l[k].matrixAutoUpdate = false; l[k].frustumCulled = false; if (it.mesh.fire) l[k].renderOrder = 2; (it.planet ? o.far : o.scene).add(l[k]); } l[k].matrix.copy(it.planet ? m4.multiplyMatrices(down, it.m) : it.m); l[k].visible = true; continue; }
    v3.copy(it.pos).applyMatrix4(view); if (v3.z > -.3 || it.size * F / -v3.z > 120) continue;
    let s = o.sprites[ns]; if (!s) { const m = new THREE.SpriteMaterial({ map: o.maps.smoke.clone(), transparent: true, depthWrite: false }); s = o.sprites[ns] = new THREE.Sprite(m); s.renderOrder = 3; o.scene.add(s); } ns++;
    const [u, v, w, h] = it.sprite; s.material.map.repeat.set(w / 256, h / 192); s.material.map.offset.set(u / 256, 1 - (v + h) / 192); s.position.copy(it.pos); s.scale.set(it.size, it.size, 1); s.visible = true; s.material.opacity = .94;
  }
  o.cam2.quaternion.copy(eye.quaternion); o.cam2.fov = eye.fov; o.cam2.updateProjectionMatrix(); eye.far = 1200; o.r.clear(); o.r.render(o.far, o.cam2); o.r.clearDepth(); o.r.render(o.scene, eye);
  ctx.drawImage(o.r.domElement, 0, 0, ctx.canvas.width, ctx.canvas.height);
  const k = ctx.canvas.width / W; drawText(sc.text, (x, y, c) => { ctx.fillStyle = c === 1 ? '#080a12' : '#fff'; ctx.fillRect(x * k, y * k, k + .5, k + .5); });
}
const prevC = document.createElement('canvas'); prevC.width = 768; prevC.height = 636; let prevT = null;
function threeWhole(ctx, T) {
  const [i, t] = TL.at(T), act = TL.acts[i], sc = act.f(t), p = transP(act, t), k = ctx.canvas.width / W;
  if (p < 1 && act.trans !== 'nuvem' && prevT !== i) { const a = TL.acts[(i + TL.acts.length - 1) % TL.acts.length]; threeFrame(prevC.getContext('2d'), a.f(a.d - .02), a, 0, a.d, T); prevT = i; }
  threeFrame(ctx, sc, act, i, t, T);
  if (p < 1) { for (const [sx, sy, w, h, dx, dy] of blits(act.trans, p)) ctx.drawImage(prevC, sx * 3, sy * 3, w * 3, h * 3, dx * k, dy * k, w * k, h * k); if (act.trans === 'zoom') { const z = zoom(p); ctx.save(); ctx.translate(CX * k, CY * k); ctx.rotate(z.a); ctx.scale(z.s, z.s); ctx.drawImage(prevC, -CX * k, -CY * k, W * k, H * k); ctx.restore(); } }
  const f = act.trans === 'nuvem' && p < 1 ? { k: 1 - p, c: [236, 242, 250] } : sc.fade; if (f && f.k > 0) { ctx.fillStyle = `rgba(${f.c},${f.k})`; ctx.fillRect(0, 0, ctx.canvas.width, ctx.canvas.height); }
}

// ---------------------------------------------------------------- page
const small = document.createElement('canvas'); small.width = W; small.height = H; const sg = small.getContext('2d'), img = sg.createImageData(W, H);
const cg = $('geo').getContext('2d'), ct = $('three').getContext('2d'), cp = $('pal').getContext('2d'), cv = $('vram').getContext('2d');
let mode = 'geo', playing = true, T = 0, last = 0, hist = [];
export function draw(at) {
  T = at; const info = geoFrame(T); geo.toImage(img); sg.putImageData(img, 0, 0); cg.imageSmoothingEnabled = false; cg.drawImage(small, 0, 0, $('geo').width, $('geo').height);
  if (mode !== 'geo') { try { threeWhole(ct, T); } catch (e) { $('erro').textContent = 'WebGL indisponível: ' + e.message; } }
  const s = geo.s, ms = geo.ms; hist.push(ms); if (hist.length > 60) hist.shift();
  $('ato').textContent = `${info.i + 1}. ${info.act.name}`; $('tempo').textContent = `${T.toFixed(1).replace('.', ',')} s de ${TL.total} s`; $('scrub').value = T;
  $('ms').textContent = ms.toFixed(1).replace('.', ','); $('bar').style.width = Math.min(100, ms / 33.3 * 100) + '%'; $('bar').className = ms > 33.3 ? 'over' : ms > 22 ? 'warn' : '';
  const n = x => Math.round(x).toLocaleString('pt-BR'), set = [...new Set(info.sc.items.filter(i => i.mesh).map(i => i.mesh))], res = k => `${n(set.reduce((a, m) => a + [m.v, m.f][k].length, 0))} / 1.023`; info.resident = set.reduce((a, m) => a + m.v.length, 0); $('st').innerHTML = [['RUNs', n(s.runs)], ['Vértices residentes', res(0)], ['Faces residentes', res(1)], ['Vértices transformados', n(s.verts)], ['Faces visíveis', n(s.drawn)], ['Pontos lisos', n(s.fillPx)], ['Pontos texturizados', n(s.texPx)], ['Fumaça e texto', n(s.sprPx)]].map(([a, b]) => `<dt>${a}</dt><dd>${b}</dd>`).join('');
  for (let i = 0; i < 256; i++) { const c = geo.pal[i].map(x => x << 3 | x >> 2); cp.fillStyle = `rgb(${c})`; cp.fillRect((i & 15) * 10, (i >> 4) * 10, 10, 10); }
  return info;
}
const BANKS = ['Telas, texto', 'Foguete', 'Plataforma', 'Fumaça', 'Transição', ...globe.tiles.map(a => a.name), 'Estação', '', '', '', ''];
BANKS.forEach((b, i) => { cv.fillStyle = b ? (b.startsWith('Terra') ? '#2f74b5' : i === 0 || i === 4 ? '#c98a2b' : '#4d9a68') : '#262b36'; cv.fillRect((i & 3) * 80 + 1, (i >> 2) * 26 + 1, 78, 24); cv.fillStyle = b ? '#fff' : '#7d8596'; cv.font = '10px system-ui'; cv.fillText(`${i} ${b || 'livre'}`.slice(0, 15), (i & 3) * 80 + 5, (i >> 2) * 26 + 16); });
const setMode = m => { mode = m; document.body.dataset.mode = m; for (const b of document.querySelectorAll('[data-m]')) b.setAttribute('aria-pressed', b.dataset.m === m); draw(T); };
document.querySelectorAll('[data-m]').forEach(b => b.onclick = () => setMode(b.dataset.m));
$('scrub').max = TL.total - .05; $('scrub').oninput = e => { play(false); draw(+e.target.value); };
const play = p => { playing = p; $('play').textContent = p ? 'Pausar' : 'Continuar'; last = 0; }; $('play').onclick = () => play(!playing);
$('acts').innerHTML = TL.acts.map((a, i) => `<button data-a="${i}">${i + 1}. ${a.name}</button>`).join(''); $('acts').onclick = e => { const a = e.target.dataset.a; if (a) draw(TL.acts[a].t0 + .001); };
addEventListener('keydown', e => { if (e.target.tagName === 'BUTTON' && e.code === 'Space') return; if (e.code === 'Space') { e.preventDefault(); play(!playing); } if (e.code === 'ArrowRight') draw((T + 1) % TL.total); if (e.code === 'ArrowLeft') draw((T - 1 + TL.total) % TL.total); });
let acc = 0; const loop = now => { if (playing) { if (last) acc += Math.min(.2, (now - last) / 1000); last = now; if (acc >= 1 / 30) { const k = Math.floor(acc * 30) / 30; acc -= k; draw((T + k) % TL.total); } } requestAnimationFrame(loop); };
window.demo = { exportAll: o => exportAll({ TL, PALS, base, stars, glyphs, aim, pitchOf, view, planetView, sortItems, palette, band, blits, transP, zoom, SKY0, STAR0, SMOKE_BANK: 3, THREE, first: [R.s2e, R.core, R.s2, R.ship, R.les, ...P.arms, R.shipE] }, o), draw, TL, geo, setMode, play, meshes: { R, P, I, E } };
setMode('geo'); $('carga').remove(); requestAnimationFrame(loop);
