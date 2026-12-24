// SPDX-License-Identifier: MIT
// Builds dist/orbita.html: one file, no network. The land mask is rasterised
// here from world-atlas (Natural Earth, public domain).
import { build } from 'esbuild';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { createRequire } from 'node:module';
import { feature } from 'topojson-client';
const require = createRequire(import.meta.url);
const topo = JSON.parse(readFileSync(require.resolve('world-atlas/land-50m.json')));
const W = 1440, H = 720, bits = new Uint8Array(W * H / 8);
const polys = feature(topo, topo.objects.land).features.flatMap(f =>
  f.geometry.type === 'Polygon' ? [f.geometry.coordinates] : f.geometry.coordinates);
// even-odd scan conversion in lon/lat
for (let y = 0; y < H; y++) {
  const lat = 90 - (y + 0.5) * 180 / H;
  for (const rings of polys) {
    const xs = [];
    for (const r of rings) for (let i = 0; i + 1 < r.length; i++) {
      const [x0, y0] = r[i], [x1, y1] = r[i + 1];
      if ((y0 > lat) !== (y1 > lat)) xs.push(x0 + (lat - y0) * (x1 - x0) / (y1 - y0));
    }
    xs.sort((a, b) => a - b);
    for (let k = 0; k + 1 < xs.length; k += 2) {
      const a = Math.max(0, Math.ceil((xs[k] + 180) * W / 360 - 0.5)), b = Math.min(W - 1, Math.floor((xs[k + 1] + 180) * W / 360 - 0.5));
      for (let x = a; x <= b; x++) bits[(y * W + x) >> 3] |= 128 >> (x & 7);
    }
  }
}
const js = await build({ entryPoints: ['src/main.js'], bundle: true, minify: true, format: 'iife', write: false,
  define: { LAND_MASK: JSON.stringify(Buffer.from(bits).toString('base64')) } });
const html = readFileSync('src/index.html', 'utf8').replace('/*BUNDLE*/', () => js.outputFiles[0].text.replaceAll('</script', '<\\/script'));
mkdirSync('dist', { recursive: true });
writeFileSync('dist/orbita.html', html);
console.log('dist/orbita.html', (html.length / 1024).toFixed(0), 'KB');
