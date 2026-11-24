// /packs/<id>/<path>: a wallpaper's files as they are in the repository, for phonto to
// download and for the live previews to load their images and videos. The gallery's own
// files (wallpaper.toml and the preview) aren't among them. The build writes each one as
// a file; the type matters only to `astro dev`, which serves them from here.
import type { APIRoute } from 'astro';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { ROOT, wallpapers } from '../../../lib/wallpapers';

const TYPES: Record<string, string> = {
  png: 'image/png',
  jpg: 'image/jpeg',
  jpeg: 'image/jpeg',
  webp: 'image/webp',
  svg: 'image/svg+xml',
  mp4: 'video/mp4',
  webm: 'video/webm',
  mov: 'video/quicktime',
  json: 'application/json',
};

export function getStaticPaths() {
  return wallpapers().flatMap((w) => w.files.map((f) => ({ params: { id: w.id, path: f.path } })));
}

export const GET: APIRoute = ({ params }) => {
  const ext = params.path!.split('.').pop()!.toLowerCase();
  return new Response(readFileSync(join(ROOT, params.id!, params.path!)), {
    headers: { 'Content-Type': TYPES[ext] ?? 'text/plain; charset=utf-8' },
  });
};
