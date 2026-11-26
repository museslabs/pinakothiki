// A card on the home page plays its wallpaper while a mouse or trackpad pointer rests on it.
// It uses the same renderer and /spec/<id>.json as the wallpaper's page. A touch screen has
// no hover, so there the card in the middle of the screen plays once the scroll stops.
// The still stays until the renderer draws its first frame. For a pack with a video, it also
// waits for the video's first frame. Then the canvas fades in over the still. When the card
// stops playing, the canvas fades out and pauses, so the next play continues where it
// stopped. Each renderer is a WebGL context, and browsers allow about 16, so this keeps 4
// built, or 2 on a phone, and drops the least recently used one first.
import { PhontoGL, withOptions, type ActionConfig, type PackOptions } from './phonto-gl';
import { fetchPack, inTurn } from './packs';

/** The width a card renders its wallpaper at, so the wallpaper's own controls look close to
 *  their desktop size. PhontoGL caps it at twice the canvas's device pixels. */
const MIN_WIDTH = 1280;
/** How long a pack's video gets to show a frame before the canvas shows anyway. */
const VIDEO_WAIT = 5000;
/** How long the pointer rests on a card before it plays, so sweeping across the grid
 *  doesn't build every wallpaper it crosses. */
const INTENT = 90;
/** On a touch screen without the scrollend event, how long the scroll must rest before the
 *  card in the middle plays. A fast swipe past six cards then builds none of them. */
const SETTLE = 150;

const reduceMotion = matchMedia('(prefers-reduced-motion: reduce)');
const touch = matchMedia('(hover: none)');
/** How many renderers stay built at once. A phone's GPU has less memory to spare. */
const maxBuilt = () => (touch.matches ? 2 : 4);
/** True when the reader turned on Data Saver or is on a 2G connection. Only Chromium
 *  reports these. On a touch screen, a pack with a video, which is megabytes, then keeps
 *  its still. */
const saveData = () => {
  const c = (navigator as Navigator & { connection?: { saveData?: boolean; effectiveType?: string } }).connection;
  return !!c && (c.saveData === true || /2g$/.test(c.effectiveType ?? ''));
};
const systemDark = matchMedia('(prefers-color-scheme: dark)');
const isDark = () => {
  const picked = document.documentElement.dataset.theme;
  return picked ? picked === 'dark' : systemDark.matches;
};

interface Slot {
  host: HTMLElement;
  canvas: HTMLCanvasElement | null;
  gl: PhontoGL | null;
  building: Promise<PhontoGL | null> | null;
  resize: ResizeObserver | null;
  wanted: boolean;
  used: number;
  slow?: ReturnType<typeof setTimeout>;
  park?: ReturnType<typeof setTimeout>;
}
const slots = new Map<HTMLElement, Slot>();
const dropped = new Error('dropped');

/** The card's state: idle, loading, live or error. A card shows loading only after 250ms,
 *  and until its canvas shows, so the wait for a pack's video counts too. Card.astro draws
 *  a spinner for it. */
const setState = (s: Slot, state: 'idle' | 'loading' | 'live' | 'error') => {
  s.host.dataset.liveState = state;
};

function slot(host: HTMLElement): Slot {
  let s = slots.get(host);
  if (!s) {
    s = { host, canvas: null, gl: null, building: null, resize: null, wanted: false, used: 0 };
    slots.set(host, s);
  }
  return s;
}

function drop(s: Slot) {
  s.gl?.dispose();
  s.resize?.disconnect();
  s.canvas?.remove();
  Object.assign(s, { gl: null, canvas: null, building: null, resize: null });
  setState(s, 'idle');
}

function evict() {
  const built = [...slots.values()].filter((s) => s.building);
  const max = maxBuilt();
  if (built.length <= max) return;
  built
    .filter((s) => !s.wanted)
    .sort((a, b) => a.used - b.used)
    .slice(0, built.length - max)
    .forEach(drop);
}

function build(s: Slot): Promise<PhontoGL | null> {
  if (s.building) return s.building;
  const { spec, options, actions } = s.host.dataset;
  const canvas = document.createElement('canvas');
  canvas.className = 'pointer-events-none absolute inset-0 size-full opacity-0 transition-opacity duration-200 ease-out motion-reduce:transition-none';
  canvas.setAttribute('aria-hidden', 'true');
  s.host.append(canvas);
  s.canvas = canvas;
  s.building = fetchPack(spec!)
    .then((pack) =>
      inTurn(s.host, () => {
        // The card was dropped while it waited its turn, so there's nothing to build.
        if (s.canvas !== canvas) throw dropped;
        const opts = JSON.parse(options!) as PackOptions;
        return new PhontoGL(canvas, withOptions(pack, opts), JSON.parse(actions!) as Record<string, ActionConfig>, [], { minWidth: MIN_WIDTH });
      }),
    )
    .then(async (gl) => {
      s.gl = gl;
      s.resize = new ResizeObserver(() => gl.resize());
      s.resize.observe(canvas);
      gl.desktop.colorScheme = isDark() ? 1 : 0;
      await gl.ready;
      return gl;
    })
    .catch((e: Error) => {
      if (e === dropped) return null;
      // The still stays. A wallpaper that can't run here, for lack of WebGL 2, still shows
      // its picture.
      console.warn(`${spec}:`, e);
      setState(s, 'error');
      return null;
    });
  return s.building;
}

/** Plays the card's wallpaper, building its renderer first if it has none. */
function play(host: HTMLElement) {
  if (reduceMotion.matches) return;
  const s = slot(host);
  s.wanted = true;
  s.used = performance.now();
  clearTimeout(s.park);
  clearTimeout(s.slow);
  if (!s.gl) s.slow = setTimeout(() => s.wanted && setState(s, 'loading'), 250);
  build(s).then(async (gl) => {
    if (!gl || !s.wanted || document.hidden) {
      clearTimeout(s.slow);
      return;
    }
    gl.desktop.colorScheme = isDark() ? 1 : 0;
    gl.resize();
    gl.start();
    await Promise.race([gl.videoFrames(), new Promise((r) => setTimeout(r, VIDEO_WAIT))]);
    // Wait one frame, so the canvas has a drawn frame before it shows.
    requestAnimationFrame(() => {
      clearTimeout(s.slow);
      if (!s.wanted || !s.canvas) return;
      s.canvas.style.transitionDuration = '';
      s.canvas.style.opacity = '1';
      setState(s, 'live');
    });
  });
  evict();
}

/** Fades back to the still in 150ms, faster than the 200ms fade in, and pauses once the
 *  canvas is hidden. */
function stop(host: HTMLElement) {
  const s = slots.get(host);
  if (!s) return;
  s.wanted = false;
  clearTimeout(s.slow);
  if (s.canvas) {
    s.canvas.style.transitionDuration = '150ms';
    s.canvas.style.opacity = '0';
  }
  if (s.host.dataset.liveState !== 'error') setState(s, 'idle');
  clearTimeout(s.park);
  s.park = setTimeout(() => !s.wanted && s.gl?.stop(), 160);
}

/** A mouse or trackpad resting on `card`, or keyboard focus inside it, plays `host`. */
function bindHover(card: HTMLElement, host: HTMLElement) {
  let timer: ReturnType<typeof setTimeout> | undefined;
  const on = () => {
    // The spec is small. Fetching it when the pointer arrives hides most of the wait.
    void fetchPack(host.dataset.spec!).catch(() => {});
    clearTimeout(timer);
    timer = setTimeout(() => play(host), INTENT);
  };
  const off = () => {
    clearTimeout(timer);
    stop(host);
  };
  card.addEventListener('pointerenter', (e) => e.pointerType === 'mouse' && on());
  card.addEventListener('pointerleave', (e) => e.pointerType === 'mouse' && off());
  card.addEventListener('focusin', (e) => (e.target as HTMLElement).matches(':focus-visible') && on());
  card.addEventListener('focusout', (e) => !card.contains(e.relatedTarget as Node) && off());
}

// ----- On a touch screen -----

// The candidates are the cards crossing a band across the middle 30% of the screen. Once
// the scroll stops, the candidate nearest the middle plays and the previous card stops. A
// card that leaves the band fades out right away, without waiting for the scroll to stop.
const centred = new Map<HTMLElement, HTMLElement>();
const inBand = new Set<HTMLElement>();
let current: HTMLElement | null = null;
let settle: ReturnType<typeof setTimeout> | undefined;

const band = new IntersectionObserver(
  (entries) => {
    for (const e of entries) {
      const card = e.target as HTMLElement;
      if (e.isIntersecting) inBand.add(card);
      else {
        inBand.delete(card);
        if (current && centred.get(card) === current) {
          stop(current);
          current = null;
        }
      }
    }
    schedule();
  },
  { rootMargin: '-35% 0px -35% 0px' },
);

function schedule() {
  clearTimeout(settle);
  if (touch.matches) settle = setTimeout(playCentre, SETTLE);
}

function playCentre() {
  if (!touch.matches) return;
  const middle = innerHeight / 2;
  let nearest: HTMLElement | null = null;
  let far = Infinity;
  for (const card of inBand) {
    const r = card.getBoundingClientRect();
    const d = Math.abs(r.top + r.height / 2 - middle);
    if (d < far) [nearest, far] = [card, d];
  }
  const host = nearest && centred.get(nearest);
  const next = host && !(host.hasAttribute('data-video') && saveData()) ? host : null;
  if (next === current) return;
  if (current) stop(current);
  current = next;
  if (next) play(next);
}

addEventListener('scroll', schedule, { passive: true });
addEventListener('scrollend', () => {
  clearTimeout(settle);
  playCentre();
});
// A tablet with a mouse, or a laptop with a touch screen, can switch between hover and touch
// while the page is open.
touch.addEventListener('change', () => {
  if (touch.matches) schedule();
  else if (current) {
    stop(current);
    current = null;
  }
});

/** Plays `host`, the card's picture, while a pointer rests on `card` or, on a touch screen,
 *  while it's the card in the middle of the screen. */
export function bindCard(card: HTMLElement, host: HTMLElement) {
  bindHover(card, host);
  centred.set(card, host);
  band.observe(card);
}

// The page's theme sets the wallpaper's dark mode. A hidden tab plays nothing. Coming back,
// a wanted card plays again through play(), so one whose renderer finished building while
// the tab was hidden still fades in and drops its spinner.
const retheme = () => {
  for (const s of slots.values()) if (s.gl) s.gl.desktop.colorScheme = isDark() ? 1 : 0;
};
new MutationObserver(retheme).observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] });
systemDark.addEventListener('change', retheme);
document.addEventListener('visibilitychange', () => {
  for (const s of slots.values()) {
    if (document.hidden) s.gl?.stop();
    else if (s.wanted) play(s.host);
  }
});
