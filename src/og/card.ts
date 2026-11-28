// Satori reads TTF but not woff2. Paths start at the project root, where astro runs.
import { readFile } from 'node:fs/promises';
import satori from 'satori';
import sharp from 'sharp';

const W = 1200;
const H = 630;
// --color-paper in sRGB, since satori doesn't read oklch.
const paper = (alpha: number) => `rgba(247,243,235,${alpha})`;

const EASE = [[1, 0], [0.987, 8.1], [0.951, 15.5], [0.896, 22.5], [0.825, 29], [0.741, 35.3], [0.648, 41.2], [0.55, 47.1], [0.45, 52.9], [0.352, 58.8], [0.259, 64.7], [0.175, 71], [0.104, 77.5], [0.049, 84.5], [0.013, 91.9], [0, 100]];
const [strength, hold, extent] = [0.86, 34, 66];
const scrim = `linear-gradient(to top, ${EASE.map(([a, p]) => `rgba(0,0,0,${(a * strength).toFixed(3)}) ${(hold + ((extent - hold) * p) / 100).toFixed(1)}%`).join(', ')})`;

const assets = (async () => {
  const [regular, medium, lyre] = await Promise.all([
    readFile('src/og/fonts/Literata-Regular.ttf'),
    readFile('src/og/fonts/Literata-Medium.ttf'),
    readFile('src/og/lyre.svg', 'utf8'),
  ]);
  return {
    fonts: [
      { name: 'Literata', data: regular, weight: 400 as const, style: 'normal' as const },
      { name: 'Literata', data: medium, weight: 500 as const, style: 'normal' as const },
    ],
    lyre: `data:image/svg+xml;base64,${Buffer.from(lyre.replace('<path ', `<path fill="${paper(0.92)}" `)).toString('base64')}`,
  };
})();

export const siteCard = { src: '/og.jpg', alt: 'The words “Interactive wallpapers for phonto” over a wallpaper’s preview, beside the Muses lyre' };

type Node = { type: string; props: Record<string, unknown> };
const h = (type: string, style: Record<string, unknown>, ...children: (Node | string)[]): Node => ({ type, props: { style, children } });
const img = (src: string, style: Record<string, number | string>): Node => ({ type: 'img', props: { src, width: style.width, height: style.height, style } });

export async function card({ title, line, image }: { title: string; line: string; image: string }) {
  const { fonts, lyre } = await assets;
  const picture = await sharp(image).resize(W, H, { fit: 'cover' }).jpeg({ quality: 90 }).toBuffer();
  const tree = h(
    'div',
    { width: W, height: H, display: 'flex', position: 'relative', background: '#000', fontFamily: 'Literata', color: paper(1) },
    img(`data:image/jpeg;base64,${picture.toString('base64')}`, { position: 'absolute', left: 0, top: 0, width: W, height: H }),
    h('div', { position: 'absolute', left: 0, top: 0, width: W, height: H, backgroundImage: scrim }),
    h(
      'div',
      { position: 'absolute', left: 64, right: 64, bottom: 54, display: 'flex', alignItems: 'flex-end', justifyContent: 'space-between' },
      h(
        'div',
        { display: 'flex', flexDirection: 'column', width: 860 },
        // Keeps a, an and the on the line of the word after them.
        h('div', { fontSize: 75, fontWeight: 500, lineHeight: 1.08, letterSpacing: -0.75, textWrap: 'balance' }, title.replace(/\b(a|an|the) /gi, '$1 ')),
        h('div', { marginTop: 14, fontSize: 26, lineHeight: 1.3, color: paper(0.8) }, line),
      ),
      img(lyre, { width: 62, height: 66, marginBottom: 2 }),
    ),
  );
  const svg = await satori(tree as Parameters<typeof satori>[0], { width: W, height: H, fonts });
  return sharp(Buffer.from(svg)).jpeg({ quality: 85, mozjpeg: true }).toBuffer();
}
