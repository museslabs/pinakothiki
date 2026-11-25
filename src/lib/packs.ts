// The packs the live previews run. The wallpaper page's plate in preview.ts and the home
// page's cards in card-preview.ts share them. Each pack downloads once, and previews build
// one at a time.
import type { PackSpec, PhontoGL } from './phonto-gl';

/** Each pack downloads once, however many previews run it. */
const packs = new Map<string, Promise<PackSpec>>();
export function fetchPack(url: string) {
  let pack = packs.get(url);
  if (!pack) {
    pack = fetch(url).then((r) => {
      if (!r.ok) throw new Error(`${url}: ${r.status} ${r.statusText}`);
      return r.json() as Promise<PackSpec>;
    });
    packs.set(url, pack);
  }
  return pack;
}

/** Previews build one at a time, each in a task of its own, and the next one starts once
 *  the last one's shaders are built. A preview's setup waits on the GPU, and while another
 *  one's shaders compile, that wait would be for all of them. The one nearest the screen
 *  goes next, so after a jump down the page the one you're looking at doesn't wait for the
 *  ones you passed. If a build throws, for example because a card dropped its canvas while it
 *  waited, the promise rejects and the next build starts. */
const waiting = new Set<{ root: HTMLElement; run: () => Promise<unknown> }>();
let building = false;
export function inTurn(root: HTMLElement, build: () => PhontoGL): Promise<PhontoGL> {
  return new Promise((resolve, reject) => {
    waiting.add({
      root,
      run: () => {
        try {
          const gl = build();
          resolve(gl);
          return gl.built;
        } catch (e) {
          reject(e);
          return Promise.resolve();
        }
      },
    });
    buildNext();
  });
}
function buildNext() {
  if (building || !waiting.size) return;
  building = true;
  setTimeout(() => {
    const away = (el: HTMLElement) => {
      const r = el.getBoundingClientRect();
      return r.bottom < 0 ? -r.bottom : Math.max(r.top - innerHeight, 0);
    };
    const next = [...waiting].reduce((a, b) => (away(b.root) < away(a.root) ? b : a));
    waiting.delete(next);
    next
      .run()
      .catch(() => {})
      .finally(() => {
        building = false;
        buildNext();
      });
  });
}
