// Runs the preview headless and saves what demo.exportAll() gives in rom/out
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
(async () => {
  const out = path.join(__dirname, 'out'); fs.mkdirSync(out, { recursive: true });
  const b = await chromium.launch(), p = await b.newPage(); p.on('pageerror', e => console.log('page:', e.message));
  await p.goto('file://' + path.join(__dirname, '../dist/orbita.html')); await p.waitForFunction(() => window.demo); await p.evaluate(() => demo.play(false));
  const meta = await p.evaluate(PACE => { const e = window.exp = demo.exportAll(PACE ? { pace: PACE } : undefined); return { parts: e.parts, stat: e.stat, log: e.log, sheetRows: e.sheetRows, wait: e.wait, n: e.frames.length, atlas: Object.fromEntries(Object.entries(e.atlas).map(([k, a]) => [k, { name: a.name, rows: a.rows }])) }; }, process.argv[2] ? process.argv[2].split(',').map(Number) : null);
  const bin = async f => Buffer.from(await p.evaluate(f), 'base64'), b64 = 'const b64=u=>{let o="";for(let i=0;i<u.length;i+=8192)o+=String.fromCharCode(...u.subarray(i,i+8192));return btoa(o)};';
  fs.writeFileSync(out + '/sheet.bin', await bin(`${b64} b64(exp.sheet)`));
  for (const k of Object.keys(meta.atlas)) fs.writeFileSync(`${out}/bank${k}.bin`, await bin(`${b64} b64(exp.atlas[${k}].data)`));
  fs.writeFileSync(out + '/frames.json', await p.evaluate(() => JSON.stringify(exp.frames))); fs.writeFileSync(out + '/meta.json', JSON.stringify(meta));
  console.log(meta.log.join('\n')); console.log(meta.stat, 'texto', meta.sheetRows, 'linhas'); await b.close();
})();
