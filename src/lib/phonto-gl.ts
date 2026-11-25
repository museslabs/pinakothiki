// A small copy of phonto's procedural renderer for the browser, in WebGL 2. It runs
// phonto's example packs unchanged: the same GLSL header and wrapper as
// src/procedural/glsl.rs, the same ping-pong buffers as src/backend/wayland/procedural.rs,
// and the same iMouse and iPointer rules as src/procedural/inputs.rs. The page gives it
// what a desktop would: the battery, the clock, the audio, the dark mode and the inputs.

export type Filter = 'nearest' | 'linear' | 'mipmap';
export type Wrap = 'clamp' | 'repeat' | 'mirror';

export interface ChannelSpec {
  kind: 'buffer' | 'texture' | 'video' | 'keyboard';
  /** The buffer, texture or video, by its place in the pack's list. */
  index: number;
  filter: Filter;
  wrap: Wrap;
}

export interface PassSpec {
  name: string;
  code: string;
  channels: ChannelSpec[];
}

export interface BufferSpec extends PassSpec {
  size: [number, number] | null;
  height: number | null;
  format: 'rgba8' | 'rgba16f' | 'rgba32f';
  once: boolean;
}

export interface InputSpec {
  name: string;
  size: number;
  default: number[];
}

export interface PackSpec {
  name: string;
  /** The frame-rate cap. null draws at the refresh rate. */
  fps: number | null;
  renderScale: number;
  audio: boolean;
  common: string | null;
  buffers: BufferSpec[];
  image: PassSpec;
  /** URLs. An empty string is an empty texture until the page calls setTexture. */
  textures: string[];
  videos: string[];
  inputs: InputSpec[];
  actions: { buffer: number; names: string[] } | null;
}

/** What a page changes in a pack before it runs it. */
export interface PackOptions {
  /** `#define` lines to change, by name, the way you'd edit the top of a common.glsl. */
  defines?: Record<string, string>;
  /** URLs for textures outside the pack, such as a live image in `~/.cache/phonto/`. An
   *  empty string leaves the channel empty until the page gives it an image. */
  textures?: Record<string, string>;
}

/** A pack as /phonto/specs/<pack>.json has it, with a page's options applied. */
export function withOptions(spec: PackSpec, { defines = {}, textures = {} }: PackOptions): PackSpec {
  const define = (code: string) => applyDefines(code, defines);
  return {
    ...spec,
    common: spec.common === null ? null : define(spec.common),
    buffers: spec.buffers.map((b) => ({ ...b, code: define(b.code) })),
    image: { ...spec.image, code: define(spec.image.code) },
    // A texture outside the pack is listed by its path in the manifest.
    textures: spec.textures.map((url) => textures[url] ?? url),
  };
}

function applyDefines(code: string, defines: Record<string, string>) {
  for (const [key, value] of Object.entries(defines)) {
    code = code.replace(new RegExp(`^([ \\t]*#define[ \\t]+${key}[ \\t]+).*$`, 'm'), `$1${value}`);
  }
  return code;
}

export interface ActionConfig {
  label?: string;
  command?: string;
}

export interface AudioFrame {
  levels: Float32Array;
  spectrum: Float32Array;
  chroma: Float32Array;
}

/** What the desktop tells the wallpaper. The page changes these fields at any time. */
export interface Desktop {
  battery: [number, number, number, number];
  colorScheme: number;
  /** Seconds since local midnight, to replace the clock's. null follows the clock. */
  secondsOverride: number | null;
  audio: AudioFrame | null;
  inputs: Record<string, number[]>;
}

const MAX_CHANNELS = 8;
const LABELS_UNIT = MAX_CHANNELS;
const MAX_LABEL = 32;
const KEYS = 256;
const TIME_WRAP = 24 * 60 * 60;
const SILENCE: AudioFrame = { levels: new Float32Array(4), spectrum: new Float32Array(32), chroma: new Float32Array(12) };

const HEADER = `#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec3 iResolution;
uniform vec3 iImageResolution;
uniform float iTime;
uniform float iTimeDelta;
uniform float iFrameRate;
uniform int iFrame;
uniform vec4 iMouse;
uniform vec4 iDate;
uniform float iSampleRate;
uniform float iChannelTime[8];
uniform vec3 iChannelResolution[8];
uniform sampler2D iChannel0;
uniform sampler2D iChannel1;
uniform sampler2D iChannel2;
uniform sampler2D iChannel3;
uniform sampler2D iChannel4;
uniform sampler2D iChannel5;
uniform sampler2D iChannel6;
uniform sampler2D iChannel7;
uniform vec4 iPointer;
uniform vec4 iAudio;
uniform float iSpectrum[32];
uniform float iChroma[12];
uniform float iColorScheme;
uniform vec4 iBattery;
uniform vec4 iLocation;
uniform vec4 iDisplays[8];
uniform int iDisplayCount;

out vec4 phonto_FragColor;
`;

const ACTION_LABELS = `uniform sampler2D iActionLabels;
uniform int iActionCount;

int iActionLabel(int action, int index) {
    if (action < 1 || action > iActionCount || index < 0 || index >= PHONTO_MAX_LABEL) {
        return 0;
    }
    vec4 t = texelFetch(iActionLabels, ivec2(index, action - 1), 0);
    return int(t.r * 255.0 + 0.5) + 256 * int(t.g * 255.0 + 0.5);
}

int iActionLabelLength(int action) {
    for (int i = 0; i < PHONTO_MAX_LABEL; i++) {
        if (iActionLabel(action, i) == 0) {
            return i;
        }
    }
    return PHONTO_MAX_LABEL;
}

bool iActionHasCommand(int action) {
    if (action < 1 || action > iActionCount) {
        return false;
    }
    return texelFetch(iActionLabels, ivec2(0, action - 1), 0).b > 0.5;
}
`;

const VERTEX = `#version 300 es
void main() {
    vec2 p = vec2(float(gl_VertexID & 1), float(gl_VertexID >> 1)) * 2.0 - 1.0;
    gl_Position = vec4(p, 0.0, 1.0);
}
`;

function fragmentSource(spec: PackSpec, pass: PassSpec, image: boolean) {
  const strip = (code: string) => code.replace(/^[ \t]*#version.*$/gm, '');
  let s = HEADER;
  if (spec.actions) s += `#define PHONTO_MAX_LABEL ${MAX_LABEL}\n${ACTION_LABELS}`;
  if (spec.inputs.length) {
    s += 'struct phonto_Inputs {\n';
    for (const input of spec.inputs) s += `    ${['float', 'vec2', 'vec3', 'vec4'][input.size - 1]} ${input.name};\n`;
    s += '};\nuniform phonto_Inputs iInput;\n';
  }
  if (spec.common) s += `#line 1 1\n${strip(spec.common)}\n`;
  s += `#line 1 0\n${strip(pass.code)}\n#line 1 2\nvoid main() {\n    phonto_FragColor = vec4(0.0, 0.0, 0.0, 1.0);\n    mainImage(phonto_FragColor, gl_FragCoord.xy);\n`;
  if (image) s += '    phonto_FragColor.a = 1.0;\n';
  return s + '}\n';
}

/** The JavaScript keyCode of each KeyboardEvent.code: the place of a key on a US keyboard,
 *  as phonto maps the keys of Wayland and macOS. */
const KEY_CODES: Record<string, number> = (() => {
  const map: Record<string, number> = {
    Backspace: 8, Tab: 9, Enter: 13, ShiftLeft: 16, ShiftRight: 16, ControlLeft: 17, ControlRight: 17,
    AltLeft: 18, AltRight: 18, CapsLock: 20, Escape: 27, Space: 32, PageUp: 33, PageDown: 34, End: 35,
    Home: 36, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, Insert: 45, Delete: 46,
    MetaLeft: 91, MetaRight: 93, Semicolon: 186, Equal: 187, Comma: 188, Minus: 189, Period: 190,
    Slash: 191, Backquote: 192, BracketLeft: 219, Backslash: 220, BracketRight: 221, Quote: 222,
  };
  for (let c = 65; c <= 90; c++) map[`Key${String.fromCharCode(c)}`] = c;
  for (let d = 0; d <= 9; d++) {
    map[`Digit${d}`] = 48 + d;
    map[`Numpad${d}`] = 96 + d;
  }
  for (let f = 1; f <= 12; f++) map[`F${f}`] = 111 + f;
  return map;
})();

/** Resolves once `done` returns true, asking every few milliseconds. */
function until(done: () => boolean) {
  return new Promise<void>((resolve) => {
    const poll = () => (done() ? resolve() : setTimeout(poll, 8));
    poll();
  });
}

interface Attachment {
  texture: WebGLTexture;
  fbo: WebGLFramebuffer;
}

interface PingPong {
  slots: [Attachment, Attachment];
  current: number;
  dims: [number, number];
}

interface CompiledPass {
  program: WebGLProgram;
  samplers: (WebGLSampler | null)[];
  u: Record<string, WebGLUniformLocation | null>;
  inputs: (WebGLUniformLocation | null)[];
}

interface Tex {
  texture: WebGLTexture;
  width: number;
  height: number;
}

/** A display of a spanned wallpaper: the element on the page that stands for it, and
 *  its part of the desktop. */
interface Placed {
  /** Where it is on the page: CSS pixels from the canvas's top left, x, y, w, h. */
  page: number[];
  /** Its iDisplays rect: pixels of the image pass from the bottom left. */
  image: number[];
  /** Where it shows on the canvas: pixels of the canvas from the bottom left, x0, y0, x1, y1. */
  canvas: number[];
}

export class PhontoGL {
  readonly gl: WebGL2RenderingContext;
  readonly spec: PackSpec;
  readonly desktop: Desktop;
  /** Called with the action's number (1 for the first name) when a click lands on it. */
  onAction: ((action: number, name: string) => void) | null = null;
  /** Called before each new frame, to update `desktop`. */
  beforeFrame: ((now: number) => void) | null = null;
  /** Resolves once the shaders are built and the pack's images are loaded, and the first
   *  frame can draw. It rejects with the error of a shader that doesn't build. */
  readonly ready: Promise<void>;
  /** Settles once the shaders are built, or have failed to. */
  readonly built: Promise<void>;
  private loaded = false;

  private passes: CompiledPass[] = [];
  private formats: number[] = [];
  private textures: Tex[] = [];
  private videos: { el: HTMLVideoElement; url: string; tex: Tex }[] = [];
  private keyboard: WebGLTexture | null = null;
  private keyRows = new Uint8Array(KEYS * 3);
  private keysChanged = false;
  private hasKeyboard = false;
  private labels: WebGLTexture | null = null;
  private vao: WebGLVertexArrayObject;
  private floatLinear: boolean;

  private dims: [number, number] = [0, 0];
  private buffers: PingPong[] = [];
  private frame = 0;
  /** With `--span`, one for each screen, and the image pass draws into `spanned`. */
  private placed: Placed[] = [];
  private spanned: Attachment | null = null;
  private displays = new Float32Array(32);
  private displayCount = 1;

  private time = 0;
  private delta = 0;
  private last: number | null = null;
  private frameRate = 0;
  private next: number | null = null;

  private pointer = { pos: [0, 0], inside: false, down: false, click: [0, 0], drag: [0, 0], clicked: false, ever: false };
  private presses: [number, number][] = [];
  private raf = 0;
  private running = false;
  private disposers: (() => void)[] = [];
  /** The narrowest image it draws, in CSS pixels at render_scale 1. */
  private minWidth: number;

  /** `screens`, if any, are elements over the canvas that stand for displays, and the
   *  wallpaper spans them as with `--span`. The canvas shows only through them.
   *  `minWidth` renders a narrower canvas wider, up to that width, and the browser scales
   *  it down. A wallpaper that sizes its controls in pixels, like the whiteboard's toolbar,
   *  then looks in a thumbnail as it does on a desktop, instead of zoomed in. The render
   *  stays within twice the canvas's device pixels. The browser scales a canvas down
   *  without mipmaps, and past 2x, fine detail like the whiteboard's dot grid turns into
   *  moiré. */
  constructor(
    readonly canvas: HTMLCanvasElement,
    spec: PackSpec,
    actions: Record<string, ActionConfig> = {},
    readonly screens: HTMLElement[] = [],
    { minWidth = 0 }: { minWidth?: number } = {},
  ) {
    this.minWidth = minWidth;
    const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, depth: false, stencil: false, preserveDrawingBuffer: false, powerPreference: 'low-power' });
    if (!gl) throw new Error('This demo needs WebGL 2.');
    this.gl = gl;
    this.spec = spec;
    const inputs: Record<string, number[]> = {};
    for (const input of spec.inputs) inputs[input.name] = input.default.slice();
    this.desktop = { battery: [1, 0, 1, 0], colorScheme: 0, secondsOverride: null, audio: null, inputs };

    const float32 = !!gl.getExtension('EXT_color_buffer_float');
    const float16 = float32 || !!gl.getExtension('EXT_color_buffer_half_float');
    this.floatLinear = !!gl.getExtension('OES_texture_float_linear');
    this.formats = spec.buffers.map((b) =>
      b.format === 'rgba8' ? gl.RGBA8 : b.format === 'rgba32f' ? (float32 ? gl.RGBA32F : float16 ? gl.RGBA16F : gl.RGBA8) : float16 ? gl.RGBA16F : gl.RGBA8,
    );

    this.vao = gl.createVertexArray()!;
    // The canvas takes its size first: resizing it waits for the GPU, and once the shaders
    // are compiling that's a wait for all of them.
    this.resize();
    // Every pass starts compiling at once, and with KHR_parallel_shader_compile the
    // browser builds them off the page's thread. Asking whether one compiled waits for it,
    // so nothing asks until they're all done: a page of demos doesn't stall while they build.
    const parallel = gl.getExtension('KHR_parallel_shader_compile');
    const vs = this.startShader(gl.VERTEX_SHADER, VERTEX);
    const all = [...spec.buffers.map((b) => [b, false] as const), [spec.image, true] as const];
    const linking = all.map(([pass, image]) => {
      const fs = this.startShader(gl.FRAGMENT_SHADER, fragmentSource(spec, pass, image));
      const program = gl.createProgram()!;
      gl.attachShader(program, vs);
      gl.attachShader(program, fs);
      gl.linkProgram(program);
      return { pass, program, fs };
    });
    const linked = parallel
      ? until(() => linking.every((l) => gl.getProgramParameter(l.program, parallel.COMPLETION_STATUS_KHR)))
      : Promise.resolve();
    const compiled = (this.built = linked.then(() => {
      try {
        this.passes = linking.map((l) => this.finishPass(vs, l.fs, l.program, l.pass));
      } finally {
        for (const l of linking) gl.deleteShader(l.fs);
        gl.deleteShader(vs);
      }
    }));

    // phonto loads every image before the first frame, and a `once` buffer counts on it:
    // zero-tv draws its tape labels from font.png on frame 0 only. So no frame draws until
    // the images are in. One that fails stays empty, as a missing watched file does.
    this.textures = spec.textures.map(() => this.emptyTexture());
    const images = Promise.all(
      spec.textures.map((url, i) => (url ? this.loadImage(url).then((img) => this.setTexture(i, img), () => {}) : null)),
    );
    this.ready = Promise.all([compiled, images]).then(() => {
      this.loaded = true;
      if (!this.running) this.draw(performance.now(), false);
    });
    // A video loads when the demo first plays, not before: zero-tv's is megabytes.
    this.videos = spec.videos.map((url) => {
      const el = document.createElement('video');
      Object.assign(el, { muted: true, loop: true, playsInline: true, preload: 'none' });
      el.setAttribute('playsinline', '');
      return { el, url, tex: this.emptyTexture() };
    });
    if (this.readsKeyboard()) {
      this.keyboard = gl.createTexture()!;
      gl.bindTexture(gl.TEXTURE_2D, this.keyboard);
      gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.R8, KEYS, 3, 0, gl.RED, gl.UNSIGNED_BYTE, this.keyRows);
      this.params(gl.NEAREST);
    }
    if (spec.actions) this.setActionLabels(actions);
    this.listen();
  }

  // ----- Setup -----

  private startShader(type: number, source: string) {
    const gl = this.gl;
    const s = gl.createShader(type)!;
    gl.shaderSource(s, source);
    gl.compileShader(s);
    return s;
  }

  /** Checks a pass that has finished linking, and gets its uniforms and samplers. */
  private finishPass(vs: WebGLShader, fs: WebGLShader, program: WebGLProgram, pass: PassSpec): CompiledPass {
    const gl = this.gl;
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) {
      for (const [s, name] of [[vs, 'vertex'], [fs, pass.name]] as const) {
        if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) {
          throw new Error(`${this.spec.name}, ${name}: ${gl.getShaderInfoLog(s)} (0:N is the pass, 1:N the common file)`);
        }
      }
      throw new Error(`${this.spec.name}, ${pass.name}: ${gl.getProgramInfoLog(program)}`);
    }

    const names = ['iResolution', 'iImageResolution', 'iTime', 'iTimeDelta', 'iFrameRate', 'iFrame', 'iMouse', 'iDate', 'iSampleRate', 'iChannelTime', 'iChannelResolution', 'iPointer', 'iAudio', 'iSpectrum', 'iChroma', 'iColorScheme', 'iBattery', 'iLocation', 'iDisplays', 'iDisplayCount', 'iActionCount', 'iActionLabels'];
    const u: CompiledPass['u'] = {};
    for (const n of names) u[n] = gl.getUniformLocation(program, n);
    gl.useProgram(program);
    for (let c = 0; c < MAX_CHANNELS; c++) gl.uniform1i(gl.getUniformLocation(program, `iChannel${c}`), c);
    gl.uniform1i(u.iActionLabels, LABELS_UNIT);

    const samplers = pass.channels.map((c) => {
      const s = gl.createSampler()!;
      // A 32-bit float buffer filters linearly only with an extension, and without it the
      // texture would read as black. Nearest is the closest that always works.
      const floatBuffer = c.kind === 'buffer' && this.formats[c.index] === gl.RGBA32F;
      const filter = c.filter === 'linear' && floatBuffer && !this.floatLinear ? 'nearest' : c.filter;
      const min = filter === 'nearest' ? gl.NEAREST : filter === 'mipmap' ? gl.LINEAR_MIPMAP_LINEAR : gl.LINEAR;
      const wrap = c.wrap === 'repeat' ? gl.REPEAT : c.wrap === 'mirror' ? gl.MIRRORED_REPEAT : gl.CLAMP_TO_EDGE;
      gl.samplerParameteri(s, gl.TEXTURE_MIN_FILTER, min);
      gl.samplerParameteri(s, gl.TEXTURE_MAG_FILTER, filter === 'nearest' ? gl.NEAREST : gl.LINEAR);
      gl.samplerParameteri(s, gl.TEXTURE_WRAP_S, wrap);
      gl.samplerParameteri(s, gl.TEXTURE_WRAP_T, wrap);
      return s;
    });
    const inputs = this.spec.inputs.map((i) => gl.getUniformLocation(program, `iInput.${i.name}`));
    return { program, samplers, u, inputs };
  }

  private params(min: number) {
    const gl = this.gl;
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, min);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  }

  private emptyTexture(): Tex {
    const gl = this.gl;
    const texture = gl.createTexture()!;
    gl.bindTexture(gl.TEXTURE_2D, texture);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([0, 0, 0, 0]));
    gl.generateMipmap(gl.TEXTURE_2D);
    this.params(gl.LINEAR);
    return { texture, width: 1, height: 1 };
  }

  /** Decoded off the page's thread, so the upload doesn't decode it on the page's. */
  private async loadImage(url: string) {
    const img = new Image();
    img.src = url;
    await img.decode();
    return img;
  }

  /** Uploads an image as texture `index`, as phonto does: straight alpha, no colour
   *  conversion, and the bottom row first, so uv (0, 0) is the bottom-left corner. */
  setTexture(index: number, source: TexImageSource) {
    const gl = this.gl;
    const t = this.textures[index];
    if (!t) return;
    gl.bindTexture(gl.TEXTURE_2D, t.texture);
    this.unpack(true);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, source);
    this.unpack(false);
    gl.generateMipmap(gl.TEXTURE_2D);
    const s = source as { width: number; height: number; naturalWidth?: number; naturalHeight?: number };
    t.width = s.naturalWidth || s.width;
    t.height = s.naturalHeight || s.height;
    if (!this.running) this.draw(performance.now(), false);
  }

  private unpack(on: boolean) {
    const gl = this.gl;
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, on);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false);
    gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL, on ? gl.NONE : gl.BROWSER_DEFAULT_WEBGL);
    gl.pixelStorei(gl.UNPACK_ALIGNMENT, on ? 4 : 1);
  }

  /** The `iActionLabels` texture: a row of code points for each action, blue = has a command. */
  setActionLabels(actions: Record<string, ActionConfig>) {
    const gl = this.gl;
    const names = this.spec.actions?.names ?? [];
    const texels = new Uint8Array(Math.max(names.length, 1) * MAX_LABEL * 4);
    names.forEach((name, row) => {
      const a = actions[name];
      const chars = [...(a?.label ?? '')].slice(0, MAX_LABEL);
      for (let i = 0; i < MAX_LABEL; i++) {
        const cp = chars[i] ? chars[i].codePointAt(0)! : 0;
        const code = cp > 0xffff ? 63 : cp;
        texels.set([code & 0xff, code >> 8, a?.command ? 255 : 0, 255], (row * MAX_LABEL + i) * 4);
      }
    });
    this.labels ??= gl.createTexture()!;
    gl.bindTexture(gl.TEXTURE_2D, this.labels);
    gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, MAX_LABEL, Math.max(names.length, 1), 0, gl.RGBA, gl.UNSIGNED_BYTE, texels);
    this.params(gl.NEAREST);
  }

  private readsKeyboard() {
    return [...this.spec.buffers, this.spec.image].some((p) => p.channels.some((c) => c.kind === 'keyboard'));
  }

  // ----- Render targets -----

  /** Matches the image to the canvas: CSS pixels, as macOS draws in points, times the
   *  pack's render_scale. A new size starts the buffers again, as on a desktop. */
  resize() {
    const r = this.canvas.getBoundingClientRect();
    const pages = this.screens.map((el) => {
      const s = el.getBoundingClientRect();
      return [s.left - r.left, s.top - r.top, s.width, s.height];
    });
    // With --span, the image is the desktop: the screens in a row with no gap between
    // them, as a desktop arranges two monitors side by side. The bezels aren't in it.
    let right = 0;
    const top = Math.min(...pages.map((p) => p[1]));
    const desk = pages.map(([, y, w, h]) => {
      const x = right;
      right += w;
      return [x, y - top, w, h];
    });
    const width = Math.max(pages.length ? right : r.width, 1);
    const height = Math.max(pages.length ? Math.max(...desk.map((d) => d[1] + d[3])) : r.height, 1);

    const dpr = Math.min(window.devicePixelRatio || 1, 1.5);
    let k = dpr * this.spec.renderScale;
    if (!pages.length) k = Math.max(k, Math.min(this.minWidth / width, 2 * (window.devicePixelRatio || 1)) * this.spec.renderScale);
    const cap = 1_100_000 * this.spec.renderScale * this.spec.renderScale;
    if (width * height * k * k > cap) k *= Math.sqrt(cap / (width * height * k * k));
    const dims: [number, number] = [Math.max(1, Math.round(width * k)), Math.max(1, Math.round(height * k))];
    // A spanned canvas covers the screens and the bezels between them, at the same scale.
    const canvas = pages.length ? [Math.max(1, Math.round(r.width * k)), Math.max(1, Math.round(r.height * k))] : dims;

    const [sx, sy] = [dims[0] / width, dims[1] / height];
    this.placed = pages.map((page, i) => {
      const [x, y, w, h] = desk[i];
      const [px, py, pw, ph] = page.map((v) => Math.round(v * k));
      return { page, image: [x * sx, (height - y - h) * sy, w * sx, h * sy], canvas: [px, canvas[1] - py - ph, px + pw, canvas[1] - py] };
    });
    this.displays.fill(0);
    this.displays.set(this.placed.length ? this.placed.flatMap((p) => p.image).slice(0, 32) : [0, 0, dims[0], dims[1]]);
    this.displayCount = Math.min(Math.max(this.placed.length, 1), 8);
    if (pages.length) this.canvas.style.clipPath = `path('${pages.map(([x, y, w, h]) => `M${x} ${y}h${w}v${h}h${-w}z`).join('')}')`;

    const resized = canvas[0] !== this.canvas.width || canvas[1] !== this.canvas.height;
    if (resized) {
      this.canvas.width = canvas[0];
      this.canvas.height = canvas[1];
    }
    if (dims[0] !== this.dims[0] || dims[1] !== this.dims[1]) {
      this.dims = dims;
      this.makeTargets();
    } else if (!resized) {
      return;
    }
    if (!this.running) this.draw(performance.now(), false);
  }

  private makeTargets() {
    const gl = this.gl;
    for (const b of this.buffers) for (const a of b.slots) this.deleteAttachment(a);
    this.buffers = this.spec.buffers.map((b, i) => {
      const dims = this.bufferDims(b);
      return { slots: [this.attachment(this.formats[i], dims), this.attachment(this.formats[i], dims)], current: 0, dims };
    });
    if (this.spanned) this.deleteAttachment(this.spanned);
    this.spanned = this.screens.length ? this.attachment(gl.RGBA8, this.dims) : null;
    this.frame = 0;
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }

  private bufferDims(b: BufferSpec): [number, number] {
    if (b.size) return b.size;
    if (b.height) return [Math.max(1, Math.min(8192, Math.round((this.dims[0] / this.dims[1]) * b.height))), b.height];
    return this.dims;
  }

  private attachment(format: number, [w, h]: [number, number]): Attachment {
    const gl = this.gl;
    const texture = gl.createTexture()!;
    gl.bindTexture(gl.TEXTURE_2D, texture);
    gl.texStorage2D(gl.TEXTURE_2D, 1, format, w, h);
    this.params(gl.NEAREST);
    const fbo = gl.createFramebuffer()!;
    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texture, 0);
    gl.clearBufferfv(gl.COLOR, 0, [0, 0, 0, 0]);
    return { texture, fbo };
  }

  private deleteAttachment(a: Attachment) {
    this.gl.deleteFramebuffer(a.fbo);
    this.gl.deleteTexture(a.texture);
  }

  // ----- Input -----

  private listen() {
    const c = this.canvas;
    const on = <K extends keyof HTMLElementEventMap>(target: HTMLElement, type: K, fn: (e: HTMLElementEventMap[K]) => void) => {
      target.addEventListener(type, fn as EventListener);
      this.disposers.push(() => target.removeEventListener(type, fn as EventListener));
    };
    const at = (e: PointerEvent) => {
      const r = c.getBoundingClientRect();
      return [e.clientX - r.left, e.clientY - r.top];
    };
    on(c, 'pointerenter', (e) => {
      this.pointer.inside = true;
      this.motion(at(e));
    });
    on(c, 'pointerleave', () => {
      this.pointer.inside = false;
    });
    on(c, 'pointermove', (e) => this.motion(at(e)));
    on(c, 'pointerdown', (e) => {
      if (e.button !== 0) return;
      const p = this.pointer;
      p.inside = true;
      this.motion(at(e));
      Object.assign(p, { down: true, clicked: true, ever: true, click: p.pos.slice(), drag: p.pos.slice() });
      if (this.presses.length === 16) this.presses.shift();
      this.presses.push([p.pos[0], p.pos[1]]);
      c.setPointerCapture?.(e.pointerId);
      // A wallpaper gets the keyboard after a click on it, as a Shadertoy canvas does.
      if (this.keyboard) {
        c.focus({ preventScroll: true });
        this.hasKeyboard = true;
      }
      this.wake();
    });
    const up = () => {
      this.pointer.down = false;
    };
    on(c, 'pointerup', up);
    on(c, 'pointercancel', up);

    if (this.keyboard) {
      on(c, 'blur', () => {
        this.hasKeyboard = false;
        this.keyRows.fill(0, 0, KEYS);
        this.keysChanged = true;
      });
      on(c, 'keydown', (e) => {
        if (!this.hasKeyboard || e.metaKey || e.ctrlKey || e.code === 'Tab') return;
        if (e.code === 'Escape') return c.blur();
        const k = KEY_CODES[e.code];
        if (k === undefined) return;
        e.preventDefault();
        if (e.repeat) return;
        this.keyRows[k] = 255;
        this.keyRows[KEYS + k] = 255;
        this.keyRows[2 * KEYS + k] ^= 255;
        this.keysChanged = true;
      });
      on(c, 'keyup', (e) => {
        const k = KEY_CODES[e.code];
        if (k === undefined) return;
        this.keyRows[k] = 0;
        this.keysChanged = true;
      });
    }
  }

  private motion(pos: number[]) {
    this.pointer.pos = pos;
    if (this.pointer.down) this.pointer.drag = pos.slice();
  }

  /** CSS pixels from the top left, to pixels of the image from the bottom left. */
  private toImage([x, y]: number[]) {
    if (this.placed.length) {
      // The screen under the pointer, or else the nearest one: a drag that leaves the
      // screens stays at the edge of the desktop, and one over a bezel jumps across it.
      let near = this.placed[0];
      let far = Infinity;
      for (const p of this.placed) {
        const [l, t, w, h] = p.page;
        const d = Math.hypot(Math.max(l - x, 0, x - l - w), Math.max(t - y, 0, y - t - h));
        if (d < far) [near, far] = [p, d];
      }
      const [l, t, w, h] = near.page;
      const [ix, iy, iw, ih] = near.image;
      const fx = Math.min(Math.max((x - l) / Math.max(w, 1), 0), 1);
      const fy = Math.min(Math.max((y - t) / Math.max(h, 1), 0), 1);
      return [ix + fx * iw, iy + (1 - fy) * ih];
    }
    const r = this.canvas.getBoundingClientRect();
    return [(x * this.dims[0]) / Math.max(r.width, 1), ((r.height - y) * this.dims[1]) / Math.max(r.height, 1)];
  }

  // ----- Frames -----

  start() {
    if (this.running) return;
    this.running = true;
    // `last` stays, so the first frame after a pause gets the gap clamped to maxDelta,
    // as phonto's Clock does after a battery pause. Starting it over from null would give
    // that frame an iTimeDelta of 0, and simulations that scale their step by it break:
    // at k = 0 the koi pond's wave step is 2h - prev with no damping, which multiplies the
    // texel-sized ripples by 5 on each trip back into view, until the water is noise.
    this.next = null;
    for (const v of this.videos) {
      if (!v.el.getAttribute('src')) v.el.src = v.url;
      v.el.play().catch(() => {});
    }
    this.wake();
  }

  stop() {
    this.running = false;
    cancelAnimationFrame(this.raf);
    this.raf = 0;
    for (const v of this.videos) v.el.pause();
  }

  get playing() {
    return this.running;
  }

  /** Settles once every video has a frame to show or has failed to load. Videos start
   *  loading only on start(), and until they have a frame, the pack draws black where each
   *  video goes. In zero-tv that is the whole room. A pack without videos settles at once. */
  videoFrames(): Promise<void> {
    const waiting = this.videos.map((v) => v.el).filter((el) => el.readyState < HTMLMediaElement.HAVE_CURRENT_DATA);
    return Promise.all(
      waiting.map((el) => new Promise<void>((resolve) => ['loadeddata', 'error'].forEach((t) => el.addEventListener(t, () => resolve(), { once: true })))),
    ).then(() => {});
  }

  private wake() {
    if (!this.running || this.raf) return;
    this.raf = requestAnimationFrame(this.loop);
  }

  private loop = (now: number) => {
    this.raf = 0;
    if (!this.running) return;
    this.raf = requestAnimationFrame(this.loop);
    const period = this.spec.fps ? 1000 / this.spec.fps : 0;
    // A few milliseconds early still counts, so 30 fps on a 60 Hz screen draws every
    // second refresh instead of drifting.
    if (this.next !== null && now < this.next - 4) return;
    this.draw(now, true);
    if (period) {
      const next = (this.next ?? now) + period;
      this.next = next <= now ? now + period : next;
    }
  };

  /** Draws one frame. `advance` false redraws the same moment, for a paused demo. */
  draw(now: number, advance: boolean) {
    const gl = this.gl;
    if (!this.loaded || !this.dims[0] || gl.isContextLost()) return;

    if (advance) {
      this.beforeFrame?.(now);
      const fps = this.spec.fps;
      const maxDelta = Math.max(0.25, fps ? 2 / fps : 0);
      const delta = this.last === null ? 0 : Math.min((now - this.last) / 1000, maxDelta);
      this.last = now;
      this.time = (this.time + delta) % TIME_WRAP;
      if (delta > 0) this.frameRate = this.frameRate === 0 ? 1 / delta : this.frameRate * 0.9 + (1 / delta) * 0.1;
      this.delta = delta;
    }

    // A click runs the action that the last frame drew under it.
    if (this.spec.actions && this.presses.length && this.frame > 0) {
      for (const p of this.presses.splice(0)) {
        const action = this.readAction(p);
        if (action) this.onAction?.(action, this.spec.actions.names[action - 1]);
      }
    }
    if (this.spec.actions && this.frame > 0) {
      const over = this.pointer.inside ? this.readAction(this.pointer.pos) : 0;
      this.canvas.style.cursor = over ? 'pointer' : '';
    }

    for (const v of this.videos) {
      if (v.el.readyState >= 2 && v.el.videoWidth) {
        gl.bindTexture(gl.TEXTURE_2D, v.tex.texture);
        this.unpack(true);
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, v.el);
        this.unpack(false);
        v.tex.width = v.el.videoWidth;
        v.tex.height = v.el.videoHeight;
      }
    }
    if (this.keyboard && this.keysChanged) {
      gl.bindTexture(gl.TEXTURE_2D, this.keyboard);
      gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
      gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, KEYS, 3, gl.RED, gl.UNSIGNED_BYTE, this.keyRows);
      // A press shows for one frame.
      this.keysChanged = this.keyRows.subarray(KEYS, 2 * KEYS).some((v) => v !== 0);
      this.keyRows.fill(0, KEYS, 2 * KEYS);
    }

    const takeClick = this.frame > 0;
    const [mouse, pointer] = this.mouseUniforms(takeClick);

    gl.bindVertexArray(this.vao);
    this.spec.buffers.forEach((b, i) => {
      // A `once` buffer keeps what it drew on the first frame.
      if (b.once && this.frame > 0) return;
      const pp = this.buffers[i];
      gl.bindFramebuffer(gl.FRAMEBUFFER, pp.slots[1 - pp.current].fbo);
      this.drawPass(this.passes[i], this.spec.buffers[i], pp.dims, mouse, pointer);
      pp.current ^= 1;
    });
    // A spanned wallpaper draws the whole desktop once, and each screen shows its part,
    // as phonto does.
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.spanned?.fbo ?? null);
    this.drawPass(this.passes[this.spec.buffers.length], this.spec.image, this.dims, mouse, pointer);
    if (this.spanned) {
      gl.bindFramebuffer(gl.READ_FRAMEBUFFER, this.spanned.fbo);
      gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, null);
      for (const { image: [x, y, w, h], canvas: [x0, y0, x1, y1] } of this.placed) {
        const r = Math.round;
        gl.blitFramebuffer(r(x), r(y), r(x + w), r(y + h), x0, y0, x1, y1, gl.COLOR_BUFFER_BIT, gl.NEAREST);
      }
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    }
    for (let unit = 0; unit <= LABELS_UNIT; unit++) gl.bindSampler(unit, null);
    this.frame++;
  }

  private mouseUniforms(takeClick: boolean) {
    const p = this.pointer;
    let mouse = [0, 0, 0, 0];
    if (p.ever) {
      const [dx, dy] = this.toImage(p.drag);
      const [cx, cy] = this.toImage(p.click);
      mouse = [dx, dy, p.down ? cx : -cx, p.clicked && takeClick ? cy : -cy];
    }
    if (takeClick) p.clicked = false;
    const [px, py] = this.toImage(p.pos);
    return [mouse, [px, py, p.inside ? 1 : 0, p.down ? 1 : 0]];
  }

  private drawPass(pass: CompiledPass, spec: PassSpec, [w, h]: [number, number], mouse: number[], pointer: number[]) {
    const gl = this.gl;
    const d = this.desktop;
    const u = pass.u;
    gl.viewport(0, 0, w, h);
    gl.useProgram(pass.program);
    gl.uniform3f(u.iResolution, w, h, 1);
    gl.uniform3f(u.iImageResolution, this.dims[0], this.dims[1], 1);
    gl.uniform1f(u.iTime, this.time);
    gl.uniform1f(u.iTimeDelta, this.delta);
    gl.uniform1f(u.iFrameRate, this.frameRate);
    gl.uniform1i(u.iFrame, this.frame);
    gl.uniform4fv(u.iMouse, mouse);
    gl.uniform4fv(u.iDate, this.date());
    gl.uniform4fv(u.iPointer, pointer);
    const audio = d.audio ?? SILENCE;
    gl.uniform4fv(u.iAudio, audio.levels);
    gl.uniform1fv(u.iSpectrum, audio.spectrum);
    gl.uniform1fv(u.iChroma, audio.chroma);
    gl.uniform1f(u.iColorScheme, d.colorScheme);
    gl.uniform4fv(u.iBattery, d.battery);
    gl.uniform4fv(u.iLocation, this.location());
    gl.uniform4fv(u.iDisplays, this.displays);
    gl.uniform1i(u.iDisplayCount, this.displayCount);
    this.spec.inputs.forEach((input, n) => {
      const v = d.inputs[input.name] ?? input.default;
      const loc = pass.inputs[n];
      if (input.size === 1) gl.uniform1f(loc, v[0] ?? 0);
      else if (input.size === 2) gl.uniform2f(loc, v[0] ?? 0, v[1] ?? 0);
      else if (input.size === 3) gl.uniform3f(loc, v[0] ?? 0, v[1] ?? 0, v[2] ?? 0);
      else gl.uniform4f(loc, v[0] ?? 0, v[1] ?? 0, v[2] ?? 0, v[3] ?? 0);
    });
    gl.uniform1f(u.iSampleRate, 44100);
    gl.uniform1fv(u.iChannelTime, new Array(8).fill(this.time));

    const resolutions = new Float32Array(MAX_CHANNELS * 3);
    for (let unit = 0; unit < MAX_CHANNELS; unit++) {
      gl.activeTexture(gl.TEXTURE0 + unit);
      const c = spec.channels[unit];
      if (!c) {
        gl.bindTexture(gl.TEXTURE_2D, null);
        gl.bindSampler(unit, null);
        continue;
      }
      let tex: WebGLTexture;
      let tw: number;
      let th: number;
      if (c.kind === 'buffer') {
        const pp = this.buffers[c.index];
        [tex, tw, th] = [pp.slots[pp.current].texture, pp.dims[0], pp.dims[1]];
      } else if (c.kind === 'texture') {
        const t = this.textures[c.index];
        [tex, tw, th] = [t.texture, t.width, t.height];
      } else if (c.kind === 'video') {
        const t = this.videos[c.index].tex;
        [tex, tw, th] = [t.texture, t.width, t.height];
      } else {
        [tex, tw, th] = [this.keyboard!, KEYS, 3];
      }
      gl.bindTexture(gl.TEXTURE_2D, tex);
      gl.bindSampler(unit, pass.samplers[unit]);
      resolutions.set([tw, th, 1], unit * 3);
    }
    gl.uniform3fv(u.iChannelResolution, resolutions);
    if (this.labels) {
      gl.uniform1i(u.iActionCount, this.spec.actions?.names.length ?? 0);
      gl.activeTexture(gl.TEXTURE0 + LABELS_UNIT);
      gl.bindTexture(gl.TEXTURE_2D, this.labels);
      gl.bindSampler(LABELS_UNIT, null);
    }
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
  }

  /** The action number that the last frame drew at `pos`, in CSS pixels. */
  private readAction(pos: number[]) {
    const gl = this.gl;
    const a = this.spec.actions;
    if (!a) return 0;
    const pp = this.buffers[a.buffer];
    const [ix, iy] = this.toImage(pos);
    const fx = ix / this.dims[0];
    const fy = iy / this.dims[1];
    if (fx < 0 || fx >= 1 || fy <= 0 || fy > 1) return 0;
    const texel = (f: number, size: number) => Math.min(Math.max(Math.floor(f * size), 0), size - 1);
    const out = new Uint8Array(4);
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, pp.slots[pp.current].fbo);
    gl.readPixels(texel(fx, pp.dims[0]), texel(fy, pp.dims[1]), 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, out);
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, null);
    return out[0];
  }

  /** iDate: year, month (0 to 11), day, and seconds since local midnight. */
  private date() {
    const n = new Date();
    const seconds = n.getHours() * 3600 + n.getMinutes() * 60 + n.getSeconds() + n.getMilliseconds() / 1000;
    return [n.getFullYear(), n.getMonth(), n.getDate(), this.desktop.secondsOverride ?? seconds];
  }

  /** iLocation without a [location]: the equator at the middle of the time zone. */
  private location() {
    const offset = -new Date().getTimezoneOffset() / 60;
    return [0, offset * 15, offset, 0];
  }

  dispose() {
    this.stop();
    for (const d of this.disposers) d();
    for (const v of this.videos) v.el.removeAttribute('src');
    this.gl.getExtension('WEBGL_lose_context')?.loseContext();
  }
}
