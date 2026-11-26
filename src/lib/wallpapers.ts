// Build time only (it reads the disk): the wallpapers of the gallery, one folder each under
// wallpapers/. A folder is a phonto wallpaper, a pack with a manifest.toml or a single .glsl
// file, plus two files of the gallery's own: wallpaper.toml, which says what it is and who
// made it, and a preview image. Everything here is checked, and anything wrong fails the
// build with every problem listed, so a pull request that adds a broken wallpaper can't be
// merged without someone seeing why.
import { createHash } from 'node:crypto';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { parse as parseToml, TomlDate } from 'smol-toml';
import type { BufferSpec, ChannelSpec, Filter, InputSpec, PackSpec, PassSpec, Wrap } from './phonto-gl';

export const ROOT = join(process.cwd(), 'wallpapers');
/** Where the site serves a wallpaper's files, for the previews and for phonto. */
export const filesUrl = (id: string) => `/packs/${id}/`;
export const REPO = 'https://github.com/museslabs/pinakothiki';

/** The controls a live preview can show under a wallpaper, standing in for the desktop. */
export const CONTROLS = ['hour', 'battery', 'load', 'temperature', 'memory', 'audio', 'workspace'] as const;
export type Control = (typeof CONTROLS)[number];

/** What a wallpaper reacts to, found in its code and its manifest. */
export const FEATURES = {
  time: 'the time',
  battery: 'the battery',
  pointer: 'the pointer',
  keyboard: 'the keyboard',
  sound: 'sound',
  commands: 'commands',
  actions: 'actions',
  dark: 'dark mode',
  video: 'video',
} as const;
export type Feature = keyof typeof FEATURES;

export interface FileEntry {
  path: string;
  size: number;
  sha256: string;
}

/** A slider for an input that none of the built-in controls stand in for. */
export interface InputControl {
  name: string;
  label: string;
  min: number;
  max: number;
  step: number;
  value: number;
}

export interface Wallpaper {
  id: string;
  title: string;
  author: string;
  summary: string;
  /** Paragraphs. */
  description: string[];
  tags: string[];
  license: string;
  added: string;
  source: string | null;
  /** The preview image, relative to the wallpaper's folder. */
  preview: string;
  /** What phonto runs: '' for the folder, a pack, or the name of its single .glsl file. */
  run: string;
  /** A file of [[input]] entries for the user's configuration, if it reads commands. */
  inputs: string | null;
  inputsText: string | null;
  /** How many commands inputs.toml suggests for each input, by name. */
  suggestions: Record<string, number>;
  /** Changes whenever any of its files does. */
  version: string;
  size: number;
  files: FileEntry[];
  features: Feature[];
  /** The input commands it reads, by name. */
  inputNames: string[];
  /** The actions a click on it can run, by name. */
  actionNames: string[];
  live: {
    controls: Control[];
    inputs: InputControl[];
    defines: Record<string, string>;
    actions: Record<string, { label: string; command: string }>;
    hint: string | null;
    keyboard: boolean;
  };
}

// ----- The rules -----

const ID = /^[a-z0-9][a-z0-9-]{0,63}$/;
const GITHUB_USER = /^[A-Za-z0-9](?:[A-Za-z0-9]|-(?=[A-Za-z0-9])){0,38}$/;
const TAG = /^[a-z0-9][a-z0-9-]{0,23}$/;
const SEGMENT = /^[A-Za-z0-9_-][A-Za-z0-9._-]*$/;
/** The files a wallpaper can ship. Anything else needs a reason, and a change here. */
const EXTENSIONS = new Set(['glsl', 'toml', 'png', 'jpg', 'jpeg', 'webp', 'svg', 'mp4', 'webm', 'mov', 'txt', 'md', 'json', 'sh', 'mjs', 'js', 'py']);
const PREVIEWS = ['preview.webp', 'preview.png', 'preview.jpg', 'preview.jpeg'];
const OWN_FILES = new Set(['wallpaper.toml', ...PREVIEWS]);
const MAX_FILES = 256;
const MAX_BYTES = 25 * 1024 * 1024;
// A 1600x900 PNG from `phonto dump` of a detailed scene comes to about 3 MB.
const MAX_PREVIEW_BYTES = 4 * 1024 * 1024;
/** Licenses that let anyone use and share a wallpaper, as SPDX ids. */
export const LICENSES = new Set([
  '0BSD', 'Apache-2.0', 'BSD-2-Clause', 'BSD-3-Clause', 'CC0-1.0', 'CC-BY-4.0', 'CC-BY-SA-4.0',
  'CC-BY-NC-4.0', 'CC-BY-NC-SA-3.0', 'CC-BY-NC-SA-4.0', 'GPL-2.0-only', 'GPL-2.0-or-later',
  'GPL-3.0-only', 'GPL-3.0-or-later', 'ISC', 'LGPL-2.1-or-later', 'LGPL-3.0-or-later',
  'AGPL-3.0-or-later', 'MIT', 'MPL-2.0', 'Unlicense', 'Zlib',
]);

// ----- Reading them -----

let cache: Wallpaper[] | null = null;

/** Every wallpaper, newest first. */
export function wallpapers(): Wallpaper[] {
  if (cache) return cache;
  const problems: string[] = [];
  const found: Wallpaper[] = [];
  // Git keeps no empty folders, so a gallery with no wallpapers yet has no wallpapers/.
  for (const entry of existsSync(ROOT) ? readdirSync(ROOT, { withFileTypes: true }) : []) {
    if (entry.name.startsWith('.')) continue;
    const where = `wallpapers/${entry.name}`;
    if (!entry.isDirectory()) {
      problems.push(`${where}: only folders belong in wallpapers/`);
      continue;
    }
    const before = problems.length;
    const w = read(entry.name, (p) => problems.push(`${where}: ${p}`));
    if (w && problems.length === before) found.push(w);
  }
  if (problems.length) {
    throw new Error(`The gallery has ${problems.length} problem${problems.length > 1 ? 's' : ''}:\n- ${problems.join('\n- ')}`);
  }
  found.sort((a, b) => b.added.localeCompare(a.added) || a.title.localeCompare(b.title));
  cache = found;
  return found;
}

export function wallpaper(id: string): Wallpaper {
  const w = wallpapers().find((x) => x.id === id);
  if (!w) throw new Error(`no wallpaper ${id}`);
  return w;
}

function read(id: string, problem: (p: string) => void): Wallpaper | null {
  if (!ID.test(id)) problem('the folder name is the id: lowercase letters, digits and dashes, up to 64');
  const dir = join(ROOT, id);
  if (!existsSync(join(dir, 'wallpaper.toml'))) {
    problem('wallpaper.toml is missing');
    return null;
  }
  let meta: Record<string, unknown>;
  try {
    meta = parseToml(readFileSync(join(dir, 'wallpaper.toml'), 'utf8'));
  } catch (e) {
    problem(`wallpaper.toml: ${(e as Error).message.split('\n')[0]}`);
    return null;
  }

  const text = (key: string, max: number, required = true): string => {
    const v = meta[key];
    if (v === undefined && !required) return '';
    if (typeof v !== 'string' || !v.trim()) {
      problem(`wallpaper.toml needs ${key}, as a string`);
      return '';
    }
    if (v.trim().length > max) problem(`${key} is longer than ${max} characters`);
    // A typed apostrophe inside a word becomes a real one: car's becomes car’s.
    return v.trim().replace(/(?<=\p{L})'(?=\p{L})/gu, '’');
  };
  const title = text('title', 60);
  const author = text('author', 39);
  if (author && !GITHUB_USER.test(author)) problem('author is the GitHub username of whoever made it');
  const summary = text('summary', 160);
  const description = text('description', 2000, false)
    .split(/\n\s*\n/)
    .map((p) => p.replace(/\s+/g, ' ').trim())
    .filter(Boolean);
  // Backticks mark code on the page, so each needs its pair.
  if (description.some((p) => p.split('`').length % 2 === 0)) problem('description has a ` without its pair');
  const license = text('license', 40);
  if (license && !LICENSES.has(license)) problem(`license ${license} isn't one the gallery takes (see CONTRIBUTING.md)`);
  const tags = Array.isArray(meta.tags) ? meta.tags : [];
  if (!tags.length || tags.length > 6) problem('tags needs one to six tags');
  for (const t of tags) if (typeof t !== 'string' || !TAG.test(t)) problem(`tag ${JSON.stringify(t)}: lowercase words, digits and dashes`);
  let added = '';
  if (meta.added instanceof TomlDate && meta.added.isDate()) added = meta.added.toISOString().slice(0, 10);
  else problem('added is the date it joined the gallery, as a TOML date: added = 2026-11-24');
  let source: string | null = null;
  if (meta.source !== undefined) {
    if (typeof meta.source === 'string' && /^https:\/\/\S+$/.test(meta.source)) source = meta.source;
    else problem('source is an https URL');
  }

  const previews = PREVIEWS.filter((p) => existsSync(join(dir, p)));
  if (previews.length > 1) problem(`it has ${previews.length} preview images, ${previews.join(' and ')}: keep one`);
  const preview = previews[0];
  if (!preview) problem(`a preview image is missing: ${PREVIEWS.join(', ')}`);
  else if (statSync(join(dir, preview)).size > MAX_PREVIEW_BYTES) problem(`${preview} is over 4 MB`);

  // The wallpaper's own files: what phonto gets.
  const files: FileEntry[] = [];
  let size = 0;
  const walk = (rel: string) => {
    for (const e of readdirSync(join(dir, rel), { withFileTypes: true })) {
      const path = rel ? `${rel}/${e.name}` : e.name;
      if (!rel && OWN_FILES.has(e.name)) continue;
      if (!SEGMENT.test(e.name)) {
        problem(`${path}: file names use letters, digits, dots, dashes and underscores, and don't start with a dot`);
        continue;
      }
      if (e.isDirectory()) {
        walk(path);
        continue;
      }
      if (!e.isFile()) {
        problem(`${path}: only plain files and folders`);
        continue;
      }
      const ext = e.name.includes('.') ? e.name.split('.').pop()!.toLowerCase() : '';
      if (!EXTENSIONS.has(ext)) problem(`${path}: a .${ext || '(none)'} file isn't one a wallpaper ships`);
      const bytes = readFileSync(join(dir, path));
      size += bytes.length;
      files.push({ path, size: bytes.length, sha256: createHash('sha256').update(bytes).digest('hex') });
    }
  };
  walk('');
  files.sort((a, b) => a.path.localeCompare(b.path));
  if (files.length > MAX_FILES) problem(`it has ${files.length} files, and the most is ${MAX_FILES}`);
  if (size > MAX_BYTES) problem(`its files come to ${(size / 1048576).toFixed(1)} MB, and the most is 25 MB`);

  // A pack, or a single shader.
  let run = '';
  let spec: PackSpec | null = null;
  const shaders = files.filter((f) => !f.path.includes('/') && f.path.endsWith('.glsl'));
  if (files.some((f) => f.path === 'manifest.toml')) {
    try {
      spec = loadSpec(id, dir);
    } catch (e) {
      problem((e as Error).message);
    }
  } else if (shaders.length === 1) {
    run = shaders[0].path;
    const code = readFileSync(join(dir, run), 'utf8');
    if (!/\bvoid\s+mainImage\s*\(/.test(code)) problem(`${run} has no mainImage, so phonto can't run it`);
    spec = single(id, code);
  } else {
    problem('it needs a manifest.toml, or exactly one .glsl file');
  }

  const inputs = files.some((f) => f.path === 'inputs.toml') ? 'inputs.toml' : null;
  const inputsText = inputs ? readFileSync(join(dir, inputs), 'utf8') : null;
  // Several entries with one name are choices, such as one per window manager, and
  // `phonto settings … --suggested` then needs a --pick.
  const suggestions: Record<string, number> = {};
  if (inputsText) {
    try {
      const entries = parseToml(inputsText).input;
      for (const e of Array.isArray(entries) ? entries : []) {
        const name = (e as Record<string, unknown>).name;
        if (typeof name === 'string') suggestions[name] = (suggestions[name] ?? 0) + 1;
      }
    } catch (e) {
      problem(`inputs.toml: ${(e as Error).message.split('\n')[0]}`);
    }
  }
  const version = createHash('sha256')
    .update(files.map((f) => `${f.path}\0${f.sha256}\n`).join(''))
    .digest('hex')
    .slice(0, 12);

  if (!spec) return null;
  const code = [spec.common ?? '', spec.image.code, ...spec.buffers.map((b) => b.code)].join('\n');
  const uses = (name: string) => new RegExp(`\\b${name}\\b`).test(code);
  const keyboard = [...spec.buffers, spec.image].some((p) => p.channels.some((c) => c.kind === 'keyboard'));
  const features: Feature[] = [];
  if (uses('iDate') || uses('iLocation')) features.push('time');
  if (uses('iBattery')) features.push('battery');
  if (uses('iMouse') || uses('iPointer')) features.push('pointer');
  if (keyboard) features.push('keyboard');
  if (spec.audio) features.push('sound');
  if (spec.inputs.length) features.push('commands');
  if (spec.actions) features.push('actions');
  if (uses('iColorScheme')) features.push('dark');
  if (spec.videos.length) features.push('video');

  const live = liveOptions(meta.preview, spec, uses, keyboard, problem);
  return {
    id,
    title,
    author,
    summary,
    description,
    tags: tags as string[],
    license,
    added,
    source,
    preview: preview ?? '',
    run,
    inputs,
    inputsText,
    suggestions,
    version,
    size,
    files,
    features,
    inputNames: spec.inputs.map((i) => i.name),
    actionNames: spec.actions?.names ?? [],
    live,
  };
}

/** What the live preview shows, from [preview] in wallpaper.toml, or else from what the
 *  wallpaper reads. */
function liveOptions(raw: unknown, spec: PackSpec, uses: (name: string) => boolean, keyboard: boolean, problem: (p: string) => void): Wallpaper['live'] {
  const p = (raw ?? {}) as Record<string, unknown>;
  const names = spec.inputs.map((i) => i.name);
  let controls: Control[];
  if (Array.isArray(p.controls)) {
    controls = p.controls.filter((c): c is Control => {
      const ok = (CONTROLS as readonly string[]).includes(c as string);
      if (!ok) problem(`preview.controls: ${JSON.stringify(c)} isn't one of ${CONTROLS.join(', ')}`);
      return ok;
    });
  } else {
    controls = [];
    if (uses('iLocation')) controls.push('hour');
    if (uses('iBattery')) controls.push('battery');
    for (const c of ['load', 'temperature', 'memory', 'workspace'] as const) if (names.includes(c)) controls.push(c);
    if (spec.audio) controls.push('audio');
  }
  // The inputs no built-in control gives get a slider each.
  const builtIn = new Set(['load', 'cores', 'temperature', 'memory', 'workspace']);
  const tuned = (p.inputs ?? {}) as Record<string, Record<string, unknown>>;
  const inputs: InputControl[] = spec.inputs
    .filter((i) => !builtIn.has(i.name) && i.size === 1)
    .map((i) => {
      const t = tuned[i.name] ?? {};
      const num = (k: string, d: number) => (typeof t[k] === 'number' ? (t[k] as number) : d);
      const min = num('min', 0);
      const max = num('max', 100);
      return { name: i.name, label: typeof t.label === 'string' ? t.label : i.name, min, max, step: num('step', (max - min) / 100), value: num('value', i.default[0] || min) };
    });
  const defines: Record<string, string> = {};
  for (const [k, v] of Object.entries((p.defines ?? {}) as Record<string, unknown>)) defines[k] = String(v);
  const actions: Wallpaper['live']['actions'] = {};
  for (const [k, v] of Object.entries((p.actions ?? {}) as Record<string, Record<string, unknown>>)) {
    actions[k] = { label: String(v.label ?? k), command: String(v.command ?? '') };
  }
  return { controls, inputs, defines, actions, hint: typeof p.hint === 'string' ? p.hint : null, keyboard };
}

// ----- The live preview's view of a wallpaper -----
// The rules follow phonto's src/procedural/pack.rs, as the Muses site's phonto-pack.ts does:
// string channels name a buffer or else an image, and each kind of channel gets phonto's
// default filter and wrap.

function single(id: string, code: string): PackSpec {
  return {
    name: id,
    fps: 60,
    renderScale: 1,
    audio: false,
    common: null,
    buffers: [],
    image: { name: 'image', code, channels: [] },
    textures: [],
    videos: [],
    inputs: [],
    actions: null,
  };
}

/** A wallpaper as phonto-gl.ts runs it, for its live preview. */
export function specOf(w: Wallpaper): PackSpec {
  const dir = join(ROOT, w.id);
  return w.run ? single(w.id, readFileSync(join(dir, w.run), 'utf8')) : loadSpec(w.id, dir);
}

/** The pack in wallpapers/<id>/. Its images and videos are URLs on the site. */
function loadSpec(id: string, dir: string): PackSpec {
  const file = (path: string, what: string) => {
    if (!SEGMENT.test(path.split('/').pop() ?? '') || path.split('/').some((s) => s === '..' || !s)) {
      throw new Error(`${what} ${path}: a file inside the wallpaper's folder`);
    }
    const full = join(dir, path);
    if (!existsSync(full)) throw new Error(`${what} ${path} doesn't exist`);
    return full;
  };
  const read = (path: string, what: string) => readFileSync(file(path, what), 'utf8');

  let m: Manifest;
  try {
    m = parseToml(read('manifest.toml', 'the manifest')) as unknown as Manifest;
  } catch (e) {
    throw new Error(`manifest.toml: ${(e as Error).message.split('\n')[0]}`);
  }
  if (!m.image?.shader) throw new Error('manifest.toml needs [image] with a shader');
  const textures: string[] = [];
  const videos: string[] = [];
  const buffers = m.buffer ?? [];
  const bufferIndex = new Map(buffers.map((b, i) => [b.name, i]));
  // Everything a wallpaper of the gallery uses comes with it: a path outside its folder,
  // such as phonto's live images in ~/.cache, wouldn't be there on anyone else's desktop.
  const asset = (path: string, list: string[], what: string) => {
    if (path.startsWith('~') || path.startsWith('/')) throw new Error(`${what} ${path} is outside the wallpaper's folder`);
    file(path, what);
    const url = `${filesUrl(id)}${path}`;
    const at = list.indexOf(url);
    if (at >= 0) return at;
    list.push(url);
    return list.length - 1;
  };

  const channel = (c: string | ChannelTable): ChannelSpec => {
    const t: ChannelTable = typeof c === 'string' ? (bufferIndex.has(c) ? { buffer: c } : { texture: c }) : c;
    let spec: Omit<ChannelSpec, 'filter' | 'wrap'>;
    let filter: Filter;
    let wrap: Wrap;
    if (t.buffer !== undefined) {
      const i = bufferIndex.get(t.buffer);
      if (i === undefined) throw new Error(`manifest.toml: no [[buffer]] is named ${t.buffer}`);
      [spec, filter, wrap] = [{ kind: 'buffer', index: i }, 'linear', 'clamp'];
    } else if (t.texture !== undefined) {
      [spec, filter, wrap] = [{ kind: 'texture', index: asset(t.texture, textures, 'the texture') }, 'mipmap', 'repeat'];
    } else if (t.video !== undefined) {
      [spec, filter, wrap] = [{ kind: 'video', index: asset(t.video, videos, 'the video') }, 'linear', 'clamp'];
    } else if (t.keyboard) {
      [spec, filter, wrap] = [{ kind: 'keyboard', index: 0 }, 'nearest', 'clamp'];
    } else {
      throw new Error('manifest.toml: a channel needs one of buffer, texture, video or keyboard');
    }
    return { ...spec, filter: (t.filter as Filter) ?? filter, wrap: (t.wrap as Wrap) ?? wrap };
  };

  const pass = (passName: string, shader: string, channels: (string | ChannelTable)[] = []): PassSpec => ({
    name: passName,
    code: read(shader, 'the shader'),
    channels: channels.map(channel),
  });

  const bufferSpecs: BufferSpec[] = buffers.map((b) => ({
    ...pass(b.name, b.shader, b.channels),
    size: b.size ?? null,
    height: b.height ?? null,
    format: b.format ?? 'rgba16f',
    once: b.once ?? false,
  }));

  const inputs: InputSpec[] = Object.entries(m.inputs ?? {}).map(([inputName, value]) => {
    const values = Array.isArray(value) ? (value as number[]) : [Number(value)];
    return { name: inputName, size: values.length, default: values };
  });

  let actions: PackSpec['actions'] = null;
  if (m.actions) {
    const i = bufferIndex.get(m.actions.buffer);
    if (i === undefined) throw new Error('manifest.toml: [actions] names no buffer');
    actions = { buffer: i, names: m.actions.names };
  }

  return {
    name: m.name ?? id,
    fps: m.fps === 0 ? null : (m.fps ?? 60),
    renderScale: m.render_scale ?? 1,
    audio: m.audio ?? false,
    common: m.common ? read(m.common, 'the common file') : null,
    buffers: bufferSpecs,
    image: pass('image', m.image.shader, m.image.channels),
    textures,
    videos,
    inputs,
    actions,
  };
}

interface ChannelTable {
  buffer?: string;
  texture?: string;
  video?: string;
  keyboard?: boolean;
  filter?: string;
  wrap?: string;
  watch?: boolean;
}

interface Manifest {
  name?: string;
  fps?: number;
  render_scale?: number;
  audio?: boolean;
  common?: string;
  buffer?: {
    name: string;
    shader: string;
    channels?: (string | ChannelTable)[];
    size?: [number, number];
    height?: number;
    format?: BufferSpec['format'];
    once?: boolean;
  }[];
  image: { shader: string; channels?: (string | ChannelTable)[] };
  inputs?: Record<string, number | number[]>;
  actions?: { buffer: string; names: string[] };
}

// ----- What phonto reads -----

/** The gallery's index.json, as `phonto install` and `phonto pinakothiki:<id>` read it.
 *  Each file is served at /packs/<id>/<path>. `previews` gives each wallpaper's preview
 *  image, a path on the site, for programs that show the gallery. */
export function index(previews: Record<string, string> = {}) {
  return {
    format: 1,
    wallpapers: wallpapers().map((w) => ({
      id: w.id,
      title: w.title,
      author: w.author,
      summary: w.summary,
      tags: w.tags,
      license: w.license,
      run: w.run,
      inputs: w.inputs,
      version: w.version,
      size: w.size,
      files: w.files,
      page: `/w/${w.id}/`,
      preview: previews[w.id] ?? null,
    })),
  };
}
