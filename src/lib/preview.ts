// Runs a wallpaper's live preview (Preview.astro): makes the renderer, plays it only while
// it's on screen (and not paused, or asked to hold still), and plays the desktop's part
// from the controls. It's phonto-demo.ts of museslabs.org, with a slider for any input a
// wallpaper reads that no built-in control stands in for.
import { PhontoGL, withOptions, type ActionConfig, type PackOptions, type PackSpec } from './phonto-gl';
import { audio } from './phonto-audio';

interface Data {
  /** The URL of the pack, /phonto/specs/<pack>.json. */
  spec: string;
  options: PackOptions;
  actions: Record<string, ActionConfig>;
}

/** Each pack downloads once, however many plates run it. */
const packs = new Map<string, Promise<PackSpec>>();
function fetchPack(url: string) {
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

/** Plates build one at a time, each in a task of its own, and the next one starts once the
 *  last one's shaders are built. A plate's setup waits on the GPU, and while another
 *  plate's shaders compile, that wait would be for all of them. The plate nearest the
 *  screen goes next, so after a jump down the page the one you're looking at doesn't wait
 *  for the ones you passed. */
const waiting = new Set<{ root: HTMLElement; run: () => Promise<unknown> }>();
let building = false;
function inTurn(root: HTMLElement, build: () => PhontoGL): Promise<PhontoGL> {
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

const reduceMotion = matchMedia('(prefers-reduced-motion: reduce)');
const systemDark = matchMedia('(prefers-color-scheme: dark)');
const isDark = () => {
  const picked = document.documentElement.dataset.theme;
  return picked ? picked === 'dark' : systemDark.matches;
};

/** Gives the renderer, or null if the wallpaper can't run here. */
export async function mountPreview(root: HTMLElement): Promise<PhontoGL | null> {
  const data = JSON.parse(root.querySelector('[data-ph-spec]')!.textContent!) as Data;
  const { actions } = data;
  const canvas = root.querySelector<HTMLCanvasElement>('[data-ph-canvas]')!;
  const toggle = root.querySelector<HTMLButtonElement>('[data-ph-toggle]')!;
  const status = root.querySelector<HTMLElement>('[data-ph-status]');
  const q = <T extends Element = HTMLInputElement>(name: string) => root.querySelector<T>(`[data-ph-${name}]`);
  const fail = (e: unknown) => {
    const error = root.querySelector<HTMLElement>('[data-ph-error]')!;
    error.textContent = e instanceof Error ? e.message : String(e);
    error.hidden = false;
    toggle.hidden = true;
    console.error(e);
  };

  let spec: PackSpec;
  let gl: PhontoGL;
  try {
    const pack = withOptions(await fetchPack(data.spec), data.options);
    spec = pack;
    gl = await inTurn(root, () => new PhontoGL(canvas, pack, actions));
  } catch (e) {
    fail(e);
    return null;
  }
  // A shader that doesn't build says so where the wallpaper would be.
  let broken = false;
  gl.ready.catch((e) => {
    broken = true;
    gl.dispose();
    fail(e);
  });
  // In dev, the renderer hangs off its canvas for poking at from the console.
  if (import.meta.env.DEV) Object.assign(canvas, { phonto: gl });
  const d = gl.desktop;
  const redraw = () => {
    if (!gl.playing) gl.draw(performance.now(), false);
  };
  const steps: ((now: number, dt: number) => void)[] = [];
  let lastNow = 0;
  gl.beforeFrame = (now) => {
    const dt = lastNow ? Math.min((now - lastNow) / 1000, 0.25) : 0;
    lastNow = now;
    for (const step of steps) step(now, dt);
  };

  // The dark mode of the "desktop" is the page's: the header toggle, else the system.
  const theme = () => {
    d.colorScheme = isDark() ? 1 : 0;
    redraw();
  };
  new MutationObserver(theme).observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] });
  systemDark.addEventListener('change', theme);
  theme();

  // ----- Controls -----

  const hour = q('hour');
  if (hour) {
    const out = q<HTMLOutputElement>('hour-out')!;
    const now = q<HTMLButtonElement>('now')!;
    const show = (h: number) => (out.value = `${String(Math.floor(h)).padStart(2, '0')}:${String(Math.floor((h % 1) * 60)).padStart(2, '0')}`);
    const clock = () => {
      const n = new Date();
      return n.getHours() + n.getMinutes() / 60 + n.getSeconds() / 3600;
    };
    hour.value = String(clock());
    show(clock());
    hour.addEventListener('input', () => {
      d.secondsOverride = Number(hour.value) * 3600;
      show(Number(hour.value));
      now.setAttribute('aria-pressed', 'false');
      redraw();
    });
    now.addEventListener('click', () => {
      d.secondsOverride = null;
      hour.value = String(clock());
      show(clock());
      now.setAttribute('aria-pressed', 'true');
      redraw();
    });
  }

  const charge = q('charge');
  if (charge) {
    const out = q<HTMLOutputElement>('charge-out')!;
    const plug = q<HTMLButtonElement>('plug')!;
    let plugged = false;
    let level = Number(charge.value) / 100;
    const apply = () => {
      d.battery = [level, plugged && level < 1 ? 1 : 0, plugged ? 1 : 0, 1];
      charge.value = String(Math.round(level * 100));
      out.value = `${Math.round(level * 100)}%`;
      plug.setAttribute('aria-pressed', String(plugged));
      redraw();
    };
    charge.addEventListener('input', () => {
      level = Number(charge.value) / 100;
      apply();
    });
    plug.addEventListener('click', () => {
      plugged = !plugged;
      apply();
    });
    // Plugged in, it charges, faster than a real one so you can watch.
    steps.push((_, dt) => {
      if (!plugged || level >= 1) return;
      level = Math.min(1, level + dt * 0.012);
      apply();
    });
    apply();
  }

  const load = q('load');
  if (load) {
    const loadOut = q<HTMLOutputElement>('load-out')!;
    // The 1, 5 and 15 minute averages, each following the slider at its own pace. The
    // minutes are seconds here, so the change shows while you watch.
    const averages = [Number(load.value), Number(load.value), Number(load.value)];
    const apply = () => {
      d.inputs.load = averages.slice();
      d.inputs.cores = [4];
      loadOut.value = Number(load.value).toFixed(2);
      redraw();
    };
    load.addEventListener('input', apply);
    steps.push((_, dt) => {
      const target = Number(load.value);
      [1.5, 5, 15].forEach((tau, i) => (averages[i] += (target - averages[i]) * (1 - Math.exp(-dt / tau))));
      d.inputs.load = averages.slice();
    });
    apply();
  }

  // Sliders that give one input as they are: the temperature and the memory.
  for (const [name, unit] of [['temperature', '°C'], ['memory', '%']] as const) {
    const slider = q(name);
    if (!slider) continue;
    const out = q<HTMLOutputElement>(`${name}-out`)!;
    const apply = () => {
      d.inputs[name] = [Number(slider.value)];
      out.value = `${slider.value}${unit}`;
      redraw();
    };
    slider.addEventListener('input', apply);
    apply();
  }

  // The wallpaper's own inputs, a slider each.
  root.querySelectorAll<HTMLInputElement>('[data-ph-input]').forEach((slider) => {
    const out = slider.parentElement!.querySelector('output')!;
    const apply = () => {
      d.inputs[slider.dataset.phInput!] = [Number(slider.value)];
      out.value = String(Number(slider.value));
      redraw();
    };
    slider.addEventListener('input', apply);
    apply();
  });

  const workspaces = root.querySelectorAll<HTMLButtonElement>('[data-ph-ws]');
  workspaces.forEach((button) =>
    button.addEventListener('click', () => {
      d.inputs.workspace = [Number(button.dataset.phWs)];
      workspaces.forEach((b) => b.setAttribute('aria-pressed', String(b === button)));
      redraw();
    }),
  );

  if (spec.audio) {
    steps.push((now) => {
      d.audio = audio.frame(now);
    });
    const play = q<HTMLButtonElement>('play');
    const song = q('song');
    const sync = (playing: boolean) => {
      if (play) {
        play.setAttribute('aria-pressed', String(playing));
        play.textContent = playing ? 'stop' : 'play a tune';
      }
    };
    audio.onChange(sync);
    sync(audio.playing);
    play?.addEventListener('click', () => (audio.playing ? audio.stop() : audio.playTune()));
    song?.addEventListener('change', () => {
      const file = song.files?.[0];
      if (file) audio.playFile(file);
      song.value = '';
    });
  }

  if (spec.actions && status) {
    gl.onAction = (_, name) => {
      const command = actions[name]?.command;
      status.textContent = command ? `$ ${command}` : `${name} has no command`;
    };
  }

  if (status && canvas.tabIndex === 0) {
    const idle = status.textContent;
    canvas.addEventListener('focus', () => (status.textContent = 'the keys go to the wallpaper. Esc gives them back'));
    canvas.addEventListener('blur', () => (status.textContent = idle));
  }

  // ----- Playing -----

  // It plays while it's on screen, unless you paused it. With reduced motion it waits for
  // Play, and shows its first frame until then.
  let paused = reduceMotion.matches;
  let visible = false;
  const update = () => {
    const run = visible && !paused && !broken && !document.hidden;
    if (run) gl.start();
    else gl.stop();
    toggle.textContent = paused ? 'Play' : 'Pause';
  };
  toggle.addEventListener('click', () => {
    paused = !paused;
    update();
  });
  document.addEventListener('visibilitychange', update);
  new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting;
    update();
  }, { rootMargin: '120px 0px' }).observe(canvas);
  new ResizeObserver(() => gl.resize()).observe(canvas);
  gl.resize();
  update();
  return gl;
}
