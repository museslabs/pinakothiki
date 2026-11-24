// /index.json: every wallpaper of the gallery, for phonto (`phonto install`, and
// `phonto pinakothiki:<id>`) and for anything else that wants the list, such as an app that
// browses the gallery. Its files are at /packs/<id>/<path>, and their sizes and SHA-256 sums
// are here, so phonto can check them. `preview` is a 960 wide WebP of each.
import type { APIRoute } from 'astro';
import { getImage } from 'astro:assets';
import { previewImage } from '../lib/images';
import { index, wallpapers } from '../lib/wallpapers';

export const GET: APIRoute = async () => {
  const previews: Record<string, string> = {};
  for (const w of wallpapers()) {
    previews[w.id] = (await getImage({ src: previewImage(w.id), width: 960, format: 'webp' })).src;
  }
  return new Response(JSON.stringify(index(previews), null, 1), { headers: { 'Content-Type': 'application/json' } });
};
