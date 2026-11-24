// The sound for the audio packs. phonto reads what your speakers play. In the page, the
// demo plays a tune of its own (or a song you pick) and analyses it with a port of
// phonto's src/procedural/audio.rs: the same windows, bands, smoothing and chroma, at the
// same 22050 Hz. One engine serves every plate on the page.
import type { AudioFrame } from './phonto-gl';

const SAMPLE_RATE = 22050;
const BANDS = 32;
const LOWEST_HZ = 40;
const HIGHEST_HZ = 11000;
const NOTE_NAMES = 12;
const CHROMA_LOWEST_HZ = 130;
const CHROMA_HIGHEST_HZ = 5000;
const WINDOW = 1024;
const LONG_WINDOW = 4096;
const HOP = WINDOW / 2;

/** phonto's analyser, run on the newest LONG_WINDOW samples. */
class Analyzer {
  readonly frame: AudioFrame = { levels: new Float32Array(4), spectrum: new Float32Array(BANDS), chroma: new Float32Array(NOTE_NAMES) };
  private re = new Float32Array(LONG_WINDOW);
  private im = new Float32Array(LONG_WINDOW);
  private reShort = new Float32Array(WINDOW);
  private imShort = new Float32Array(WINDOW);

  constructor(private rate: number) {}

  /** Runs the analysis once, then the smoothing `hops` times, as phonto smooths once per
   *  hop of 512 samples and the page draws less often than that. */
  update(samples: Float32Array, hops: number) {
    const recent = samples.subarray(LONG_WINDOW - WINDOW);
    let sum = 0;
    for (const s of recent) sum += s * s;
    const rms = Math.sqrt(sum / WINDOW);
    const silent = rms < 0.0001;

    // The spectrum, from the short window.
    hann(recent, this.reShort);
    this.imShort.fill(0);
    fft(this.reShort, this.imShort);
    const levels = [0, 0, 0, Math.sqrt(Math.min(Math.max(rms - 0.0005, 0) * 5, 1))];
    const spectrum = new Float32Array(BANDS);
    const edge = (band: number) => LOWEST_HZ * (HIGHEST_HZ / LOWEST_HZ) ** (band / BANDS);
    for (let i = 0; i < BANDS; i++) {
      const low = edge(i);
      const high = edge(i + 1);
      const start = Math.max(Math.floor((low * WINDOW) / this.rate), 1);
      const end = Math.min(Math.max(Math.ceil((high * WINDOW) / this.rate), start + 1), WINDOW / 2);
      let power = 0;
      for (let k = start; k < end; k++) power = Math.max(power, this.reShort[k] ** 2 + this.imShort[k] ** 2);
      const amplitude = (Math.sqrt(power) * 4) / WINDOW;
      const target = silent ? 0 : Math.min(Math.max((20 * Math.log10(Math.max(amplitude, 1e-8)) + 72) / 66, 0), 1);
      spectrum[i] = target;
      const group = low < 220 ? 0 : low < 3500 ? 1 : 2;
      levels[group] = Math.max(levels[group], target);
    }

    // The chroma, from the long window.
    hann(samples, this.re);
    this.im.fill(0);
    fft(this.re, this.im);
    const binHz = this.rate / LONG_WINDOW;
    const chroma = new Float32Array(NOTE_NAMES);
    for (let k = Math.ceil(CHROMA_LOWEST_HZ / binHz); k <= Math.floor(CHROMA_HIGHEST_HZ / binHz); k++) {
      const note = 69 + 12 * Math.log2((k * binHz) / 440);
      const nearest = Math.round(note);
      const weight = Math.cos(Math.PI * (note - nearest)) ** 2;
      const name = ((nearest % 12) + 12) % 12;
      chroma[name] += weight * Math.sqrt(this.re[k] ** 2 + this.im[k] ** 2);
    }
    const strongest = Math.max(...chroma);
    for (let i = 0; i < NOTE_NAMES; i++) chroma[i] = silent || strongest <= 0 ? 0 : chroma[i] / strongest;

    for (let h = 0; h < hops; h++) {
      for (let i = 0; i < BANDS; i++) smooth(this.frame.spectrum, i, spectrum[i]);
      for (let i = 0; i < 4; i++) smooth(this.frame.levels, i, levels[i]);
      for (let i = 0; i < NOTE_NAMES; i++) smooth(this.frame.chroma, i, chroma[i]);
    }
  }

  /** Lets the values fall to silence, as they do when the sound stops. */
  fade(hops: number) {
    for (let h = 0; h < hops; h++) {
      for (const arr of [this.frame.spectrum, this.frame.levels, this.frame.chroma]) for (let i = 0; i < arr.length; i++) smooth(arr, i, 0);
    }
  }
}

function smooth(values: Float32Array, i: number, target: number) {
  values[i] += (target - values[i]) * (target > values[i] ? 0.6 : 0.1);
}

function hann(samples: Float32Array, out: Float32Array) {
  const last = samples.length - 1;
  for (let i = 0; i < samples.length; i++) out[i] = samples[i] * (0.5 - 0.5 * Math.cos((2 * Math.PI * i) / last));
}

function fft(re: Float32Array, im: Float32Array) {
  const n = re.length;
  for (let i = 1, j = 0; i < n; i++) {
    let bit = n >> 1;
    for (; j & bit; bit >>= 1) j ^= bit;
    j ^= bit;
    if (i < j) {
      [re[i], re[j]] = [re[j], re[i]];
      [im[i], im[j]] = [im[j], im[i]];
    }
  }
  for (let width = 2; width <= n; width *= 2) {
    const angle = (-2 * Math.PI) / width;
    const [sin, cos] = [Math.sin(angle), Math.cos(angle)];
    for (let base = 0; base < n; base += width) {
      let wr = 1;
      let wi = 0;
      for (let off = 0; off < width / 2; off++) {
        const a = base + off;
        const b = a + width / 2;
        const tr = wr * re[b] - wi * im[b];
        const ti = wr * im[b] + wi * re[b];
        re[b] = re[a] - tr;
        im[b] = im[a] - ti;
        re[a] += tr;
        im[a] += ti;
        [wr, wi] = [wr * cos - wi * sin, wr * sin + wi * cos];
      }
    }
  }
}

type Listener = (playing: boolean) => void;

/** The page's one audio engine. Plates read `frame()` each time they draw. */
class Engine {
  private ctx: AudioContext | null = null;
  private analyser: AnalyserNode | null = null;
  private analyzer: Analyzer | null = null;
  private master: GainNode | null = null;
  private samples = new Float32Array(LONG_WINDOW);
  private raw = new Float32Array(LONG_WINDOW);
  private decimate = 1;
  private lastHop = -1;
  private lastUpdate = -1;
  private tune: Tune | null = null;
  private song: HTMLAudioElement | null = null;
  private listeners = new Set<Listener>();

  get playing() {
    return !!this.tune || !!(this.song && !this.song.paused);
  }

  onChange(fn: Listener) {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  private emit() {
    for (const fn of this.listeners) fn(this.playing);
  }

  private setup() {
    if (this.ctx) return this.ctx;
    // At phonto's own rate when the browser allows it. Otherwise every few samples of a
    // faster rate make one, so the windows still cover the same time.
    let ctx: AudioContext;
    try {
      ctx = new AudioContext({ sampleRate: SAMPLE_RATE });
    } catch {
      ctx = new AudioContext();
    }
    this.decimate = Math.max(1, Math.round(ctx.sampleRate / SAMPLE_RATE));
    this.analyzer = new Analyzer(ctx.sampleRate / this.decimate);
    this.raw = new Float32Array(LONG_WINDOW * this.decimate);
    this.analyser = ctx.createAnalyser();
    this.analyser.fftSize = Math.min(32768, LONG_WINDOW * this.decimate);
    this.master = ctx.createGain();
    this.master.gain.value = 0.8;
    this.master.connect(ctx.destination);
    this.master.connect(this.analyser);
    this.ctx = ctx;
    return ctx;
  }

  playTune() {
    this.stop();
    const ctx = this.setup();
    void ctx.resume();
    this.tune = new Tune(ctx, this.master!);
    this.emit();
  }

  playFile(file: File) {
    this.stop();
    const ctx = this.setup();
    void ctx.resume();
    const el = new Audio(URL.createObjectURL(file));
    el.loop = true;
    ctx.createMediaElementSource(el).connect(this.master!);
    el.addEventListener('pause', () => this.emit());
    el.addEventListener('play', () => this.emit());
    void el.play();
    this.song = el;
    this.emit();
  }

  stop() {
    this.tune?.stop();
    this.tune = null;
    if (this.song) {
      this.song.pause();
      URL.revokeObjectURL(this.song.src);
      this.song = null;
    }
    this.emit();
  }

  /** The audio frame for this moment. Several plates can ask in one page frame. */
  frame(now: number): AudioFrame | null {
    if (!this.analyzer || !this.ctx || !this.analyser) return null;
    if (now === this.lastUpdate) return this.analyzer.frame;
    this.lastUpdate = now;
    const hop = Math.floor((this.ctx.currentTime * this.ctx.sampleRate) / this.decimate / HOP);
    const hops = this.lastHop < 0 ? 1 : Math.min(Math.max(hop - this.lastHop, 0), 12);
    this.lastHop = hop;
    if (!hops) return this.analyzer.frame;
    if (!this.playing) {
      this.analyzer.fade(hops);
      return this.analyzer.frame;
    }
    const raw = this.raw.subarray(this.raw.length - this.analyser.fftSize);
    this.analyser.getFloatTimeDomainData(raw);
    const d = this.decimate;
    const offset = raw.length - LONG_WINDOW * d;
    for (let i = 0; i < LONG_WINDOW; i++) {
      let s = 0;
      for (let k = 0; k < d; k++) s += raw[offset + i * d + k] ?? 0;
      this.samples[i] = s / d;
    }
    this.analyzer.update(this.samples, hops);
    return this.analyzer.frame;
  }
}

/** A short loop for the lyre: a bass note, a plucked arpeggio, and a shaker on the
 *  off-beats, so the low, middle and high strings each get something to play. */
class Tune {
  readonly start: number;
  private timer: number;
  private scheduled = 0;
  private out: GainNode;

  constructor(private ctx: AudioContext, master: GainNode) {
    this.out = ctx.createGain();
    this.out.gain.value = 0.32;
    this.out.connect(master);
    const beat = 60 / 84;
    // A minor, F, C, G: the root, then the arpeggio, as MIDI notes.
    const bars = [
      [45, [57, 60, 64, 69, 64, 60, 72, 64]],
      [41, [53, 57, 60, 65, 60, 57, 69, 60]],
      [36, [55, 60, 64, 67, 64, 60, 72, 67]],
      [43, [55, 59, 62, 67, 62, 59, 71, 62]],
    ] as const;
    this.start = ctx.currentTime + 0.08;
    const schedule = () => {
      const until = ctx.currentTime + 0.4;
      for (;;) {
        const step = this.scheduled;
        const t = this.start + step * (beat / 2);
        if (t > until) break;
        const [root, arp] = bars[Math.floor(step / 8) % bars.length];
        const i = step % 8;
        if (i === 0) this.pluck(t, root, 2.6, 0.9, 900);
        if (i === 4) this.pluck(t, root + 12, 1.2, 0.35, 700);
        this.pluck(t, arp[i], 1.4, 0.38, 3200);
        if (i % 2 === 1) this.shaker(t);
        this.scheduled++;
      }
    };
    schedule();
    this.timer = window.setInterval(schedule, 100);
  }

  private pluck(t: number, midi: number, decay: number, level: number, bright: number) {
    const ctx = this.ctx;
    const f = 440 * 2 ** ((midi - 69) / 12);
    const env = ctx.createGain();
    env.gain.setValueAtTime(0, t);
    env.gain.linearRampToValueAtTime(level, t + 0.004);
    env.gain.exponentialRampToValueAtTime(0.0008, t + decay);
    const tone = ctx.createBiquadFilter();
    tone.type = 'lowpass';
    tone.frequency.setValueAtTime(bright, t);
    tone.frequency.exponentialRampToValueAtTime(Math.max(f * 1.5, 200), t + decay * 0.6);
    tone.connect(env).connect(this.out);
    for (const [mult, gain, type] of [[1, 1, 'triangle'], [2, 0.35, 'sine'], [3, 0.12, 'sine']] as const) {
      const osc = ctx.createOscillator();
      osc.type = type;
      osc.frequency.value = f * mult;
      const g = ctx.createGain();
      g.gain.value = gain;
      osc.connect(g).connect(tone);
      osc.start(t);
      osc.stop(t + decay + 0.05);
    }
  }

  private shaker(t: number) {
    const ctx = this.ctx;
    const length = Math.floor(ctx.sampleRate * 0.06);
    const buffer = ctx.createBuffer(1, length, ctx.sampleRate);
    const data = buffer.getChannelData(0);
    for (let i = 0; i < length; i++) data[i] = (Math.random() * 2 - 1) * (1 - i / length) ** 3;
    const src = ctx.createBufferSource();
    src.buffer = buffer;
    const hp = ctx.createBiquadFilter();
    hp.type = 'highpass';
    hp.frequency.value = Math.min(6000, ctx.sampleRate / 2 - 500);
    const g = ctx.createGain();
    g.gain.value = 0.22;
    src.connect(hp).connect(g).connect(this.out);
    src.start(t);
  }

  stop() {
    clearInterval(this.timer);
    const t = this.ctx.currentTime;
    this.out.gain.setTargetAtTime(0, t, 0.05);
    setTimeout(() => this.out.disconnect(), 400);
  }
}

export const audio = new Engine();
