// Builds labels.png, the text atlas of the dashboard: the digits, the words and the
// warning lights, as signed distance fields, so the shader draws them sharp at any size
// and can give them a glow. It needs node and rsvg-convert, and the fonts Adwaita Sans
// and JetBrainsMono Nerd Font Mono. Run it from this directory:
//
//   node labels.mjs
//
// It writes labels.png, and where each item is in it to common.glsl, between
// the lines "labels.mjs writes from here..." and "...to here.".
import { execFileSync } from 'node:child_process';
import { writeFileSync, readFileSync, mkdtempSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import zlib from 'node:zlib';

const W = 2048;
const SS = 2; // supersampling
const SPREAD = 14; // atlas pixels each way
const PAD = SPREAD + 1;

const SANS = 'Adwaita Sans';
const ICONS = 'JetBrainsMono Nerd Font Mono';

// Bands: each has a font and one baseline, so every item in it shares the baseline.
const bands = {
  glyph: { family: SANS, size: 150, weight: 300, spacing: 0, height: 176, baseline: 146 },
  // The same glyphs, small and heavier, for the small numbers: drawn from the big
  // ones, they would come from mipmaps so small that the glyphs blur together.
  small: { family: SANS, size: 46, weight: 500, spacing: 0, height: 66, baseline: 48 },
  word: { family: SANS, size: 46, weight: 500, spacing: 0.16, height: 66, baseline: 48 },
  icon: { family: ICONS, size: 104, weight: 400, spacing: 0, height: 140, baseline: 112 },
};

// The glyphs that aren't digits get a name in the shader.
const symbols = { '%': 'PERCENT', '°': 'DEGREE', '.': 'DOT', ':': 'COLON', '-': 'MINUS', C: 'CELSIUS' };
const glyphs = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9', ...Object.keys(symbols)];
// ECO to SPORT+, the days and the months each follow one another.
const words = [
  'CPU', 'MEMORY', 'LOAD', 'IN USE', 'TRIP', 'ECO', 'COMFORT', 'SPORT', 'SPORT+',
  'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN',
  'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
];
// Material Design Icons, as Nerd Fonts number them.
const icons = {
  ENGINE: 0xf01fa, // check engine: more load than cores
  HOT: 0xf0e01, // a thermometer with a !
  BATTERY_LOW: 0xf0083, // a battery with a !
  CHARGING: 0xf0084,
  MEMORY: 0xf061a, // a memory module
  PLUG: 0xf06a5,
  THERMOMETER: 0xf050f,
  BATTERY: 0xf0079,
};

const items = [
  ...glyphs.map((t) => ({ band: 'glyph', text: t, name: `G_${t}` })),
  ...glyphs.map((t) => ({ band: 'small', text: t, name: `S_${t}` })),
  ...words.map((t) => ({ band: 'word', text: t, name: `W_${t.replace('+', '_PLUS').replace(' ', '_')}` })),
  ...Object.entries(icons).map(([name, cp]) => ({ band: 'icon', text: String.fromCodePoint(cp), name: `I_${name}` })),
];

const esc = (t) => t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const textEl = (item, x, y) => {
  const b = bands[item.band];
  return `<text x="${x}" y="${y}" font-family="${b.family}" font-size="${b.size}" font-weight="${b.weight}" letter-spacing="${b.spacing * b.size}">${esc(item.text)}</text>`;
};
const dir = mkdtempSync(join(tmpdir(), 'labels-'));
function render(svg, h) {
  const file = join(dir, 'a.svg');
  writeFileSync(file, svg);
  const png = execFileSync('rsvg-convert', ['-z', String(SS), file]);
  return decodePng(png, W * SS, h * SS);
}
const svgOf = (h, body) => `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${h}" viewBox="0 0 ${W} ${h}"><g fill="white">${body}</g></svg>`;

// 1. Measure: each item on its own line, at x = 100.
const LINE = 200;
const mh = items.length * LINE;
const measured = render(svgOf(mh, items.map((it, i) => textEl(it, 100, i * LINE + 150)).join('')), mh);
for (const [i, it] of items.entries()) {
  const box = inkBox(measured, 0, i * LINE * SS, W * SS, (i + 1) * LINE * SS);
  if (!box) throw new Error(`no ink for ${it.text}`);
  // In atlas pixels, relative to the text origin (x = 100, baseline = 150).
  it.ink = { left: box[0] / SS - 100, right: box[2] / SS - 100, top: box[1] / SS - (i * LINE + 150), bottom: box[3] / SS - (i * LINE + 150) };
}

// 2. Pack the items into rows, a band at a time.
let y = 0;
const placed = [];
for (const name of Object.keys(bands)) {
  const b = bands[name];
  let x = 0;
  let rowY = y;
  for (const it of items.filter((i) => i.band === name)) {
    const w = Math.ceil(it.ink.right - it.ink.left) + 2 * PAD;
    if (x + w > W) {
      x = 0;
      rowY += b.height;
    }
    it.x0 = x;
    it.x1 = x + w;
    it.y0 = rowY;
    it.y1 = rowY + b.height;
    it.originX = x + PAD - it.ink.left;
    it.originY = rowY + b.baseline;
    placed.push(it);
    x += w + 2;
  }
  y = rowY + b.height;
}
const H = Math.ceil(y / 64) * 64;

// 3. Render the atlas, and make the distance field.
const img = render(svgOf(H, placed.map((it) => textEl(it, it.originX, it.originY)).join('')), H);
const sdf = distanceField(img, W * SS, H * SS);
const out = new Uint8Array(W * H);
for (let j = 0; j < H; j++) {
  for (let i = 0; i < W; i++) {
    let d = 0;
    for (let dy = 0; dy < SS; dy++) for (let dx = 0; dx < SS; dx++) d += sdf[(j * SS + dy) * W * SS + i * SS + dx];
    d /= SS * SS * SS; // the mean, in atlas pixels
    out[j * W + i] = Math.round(255 * Math.min(1, Math.max(0, 0.5 - d / (2 * SPREAD))));
  }
}
writeFileSync('labels.png', encodePng(out, W, H));

// 4. The table, into common.glsl.
const capOf = (band) => Math.round(-items.find((i) => i.band === band && /[A-Z0-9]/.test(i.text)).ink.top);
const rects = (band) => placed.filter((i) => i.band === band).map((it) => `vec4(${it.x0}.0, ${it.y0}.0, ${it.x1}.0, ${it.y1}.0)`);
const array = (name, band) => {
  const r = rects(band);
  const rows = [];
  for (let i = 0; i < r.length; i += 3) rows.push(`    ${r.slice(i, i + 3).join(', ')}`);
  return `const vec4 ${name}[${r.length}] = vec4[${r.length}](\n${rows.join(',\n')});`;
};
const icon = placed.filter((i) => i.band === 'icon');
const middle = (icon[0].originY + (icon[0].ink.top + icon[0].ink.bottom) / 2).toFixed(1);
const tall = Math.max(...icon.map((i) => i.ink.bottom - i.ink.top)).toFixed(1);
const table = (`const vec2 ATLAS = vec2(${W}.0, ${H}.0);
const float SPREAD = ${SPREAD}.0;
const float PAD = ${PAD}.0;
const float GLYPH_BASE = ${bands.glyph.baseline}.0;
const float GLYPH_CAP = ${capOf('glyph')}.0;
const float SMALL_BASE = ${bands.small.baseline}.0;
const float SMALL_CAP = ${capOf('small')}.0;
const float WORD_BASE = ${bands.word.baseline}.0;
const float WORD_CAP = ${capOf('word')}.0;
const float ICON_MIDDLE = ${middle};
const float ICON_HEIGHT = ${tall};

// ${glyphs.join(' ')}, big and light, then small and heavier.
${array('GLYPH', 'glyph')}
${array('SMALL', 'small')}
${glyphs.map((g, i) => (symbols[g] ? `const int ${symbols[g]} = ${i};\n` : '')).join('')}
${array('WORD', 'word')}
${placed.filter((i) => i.band === 'word').map((it, i) => `const int ${it.name} = ${i};`).join('\n')}

${array('ICON', 'icon')}
${Object.keys(icons).map((name, i) => `const int I_${name} = ${i};`).join('\n')}`);
const from = '// labels.mjs writes from here...\n';
const to = '// ...to here.\n';
const common = readFileSync('common.glsl', 'utf8');
const a = common.indexOf(from);
const b = common.indexOf(to);
if (a < 0 || b < a) throw new Error('common.glsl has no place for the table');
writeFileSync('common.glsl', common.slice(0, a + from.length) + table + '\n' + common.slice(b));
console.error(`labels.png: ${W} x ${H}`);

// ----- helpers -----

function inkBox(a, x0, y0, x1, y1) {
  let l = Infinity, t = Infinity, r = -Infinity, b = -Infinity;
  for (let y = y0; y < y1; y++) {
    for (let x = x0; x < x1; x++) {
      if (a[y * W * SS + x] > 8) {
        if (x < l) l = x;
        if (x > r) r = x;
        if (y < t) t = y;
        if (y > b) b = y;
      }
    }
  }
  return l === Infinity ? null : [l, t, r + 1, b + 1];
}

// The coverage of each pixel (0 to 255) in, distances in pixels out: positive outside.
// Anti-aliased edges count as partly in, as Mapbox's TinySDF does.
function distanceField(a, w, h) {
  const INF = 1e20;
  const n = w * h;
  const outer = new Float64Array(n);
  const inner = new Float64Array(n);
  for (let i = 0; i < n; i++) {
    const v = a[i] / 255;
    if (v >= 0.999) {
      outer[i] = 0;
      inner[i] = INF;
    } else if (v <= 0.001) {
      outer[i] = INF;
      inner[i] = 0;
    } else {
      const d = 0.5 - v;
      outer[i] = d > 0 ? d * d : 0;
      inner[i] = d < 0 ? d * d : 0;
    }
  }
  edt(outer, w, h);
  edt(inner, w, h);
  const out = new Float32Array(n);
  for (let i = 0; i < n; i++) out[i] = Math.sqrt(outer[i]) - Math.sqrt(inner[i]);
  return out;
}

// Felzenszwalb and Huttenlocher's squared distance transform, in place.
function edt(grid, w, h) {
  const size = Math.max(w, h);
  const f = new Float64Array(size), d = new Float64Array(size), z = new Float64Array(size + 1);
  const v = new Int32Array(size);
  for (let x = 0; x < w; x++) {
    for (let y = 0; y < h; y++) f[y] = grid[y * w + x];
    edt1d(f, d, v, z, h);
    for (let y = 0; y < h; y++) grid[y * w + x] = d[y];
  }
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) f[x] = grid[y * w + x];
    edt1d(f, d, v, z, w);
    for (let x = 0; x < w; x++) grid[y * w + x] = d[x];
  }
}
function edt1d(f, d, v, z, n) {
  let k = 0;
  v[0] = 0;
  z[0] = -1e20;
  z[1] = 1e20;
  for (let q = 1; q < n; q++) {
    let s = (f[q] + q * q - (f[v[k]] + v[k] * v[k])) / (2 * q - 2 * v[k]);
    while (s <= z[k]) {
      k--;
      s = (f[q] + q * q - (f[v[k]] + v[k] * v[k])) / (2 * q - 2 * v[k]);
    }
    k++;
    v[k] = q;
    z[k] = s;
    z[k + 1] = 1e20;
  }
  k = 0;
  for (let q = 0; q < n; q++) {
    while (z[k + 1] < q) k++;
    d[q] = (q - v[k]) * (q - v[k]) + f[v[k]];
  }
}

// The alpha of an 8-bit RGBA PNG, as rsvg-convert writes it.
function decodePng(buf, w, h) {
  let p = 8;
  const idat = [];
  let width = 0, height = 0, type = 0;
  while (p < buf.length) {
    const len = buf.readUInt32BE(p);
    const kind = buf.toString('latin1', p + 4, p + 8);
    const data = buf.subarray(p + 8, p + 8 + len);
    if (kind === 'IHDR') {
      width = data.readUInt32BE(0);
      height = data.readUInt32BE(4);
      type = data[9];
      if (data[8] !== 8 || type !== 6 || data[12] !== 0) throw new Error('expected 8-bit RGBA, not interlaced');
    } else if (kind === 'IDAT') idat.push(data);
    p += 12 + len;
  }
  if (width !== w || height !== h) throw new Error(`expected ${w}x${h}, got ${width}x${height}`);
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const bpp = 4, stride = width * bpp;
  const pix = new Uint8Array(height * stride);
  for (let y = 0; y < height; y++) {
    const ft = raw[y * (stride + 1)];
    const src = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
    const row = y * stride;
    for (let x = 0; x < stride; x++) {
      const a = x >= bpp ? pix[row + x - bpp] : 0;
      const b = y > 0 ? pix[row - stride + x] : 0;
      const c = x >= bpp && y > 0 ? pix[row - stride + x - bpp] : 0;
      let v = src[x];
      if (ft === 1) v += a;
      else if (ft === 2) v += b;
      else if (ft === 3) v += (a + b) >> 1;
      else if (ft === 4) {
        const pp = a + b - c, pa = Math.abs(pp - a), pb = Math.abs(pp - b), pc = Math.abs(pp - c);
        v += pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
      }
      pix[row + x] = v & 255;
    }
  }
  const alpha = new Uint8Array(width * height);
  for (let i = 0; i < width * height; i++) alpha[i] = pix[i * 4 + 3];
  return alpha;
}

function encodePng(gray, w, h) {
  const raw = Buffer.alloc((w + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (w + 1)] = 1; // Sub
    for (let x = 0; x < w; x++) raw[y * (w + 1) + 1 + x] = (gray[y * w + x] - (x ? gray[y * w + x - 1] : 0)) & 255;
  }
  const chunk = (kind, data) => {
    const out = Buffer.alloc(12 + data.length);
    out.writeUInt32BE(data.length, 0);
    out.write(kind, 4, 'latin1');
    data.copy(out, 8);
    out.writeUInt32BE(crc32(Buffer.concat([Buffer.from(kind, 'latin1'), data])), 8 + data.length);
    return out;
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8;
  ihdr[9] = 0; // grayscale
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}
function crc32(buf) {
  let c = ~0;
  for (const byte of buf) {
    c ^= byte;
    for (let k = 0; k < 8; k++) c = c & 1 ? (c >>> 1) ^ 0xedb88320 : c >>> 1;
  }
  return ~c >>> 0;
}
