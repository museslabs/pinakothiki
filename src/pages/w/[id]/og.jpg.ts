import type { APIRoute } from 'astro';
import { card } from '../../../og/card';
import { previewPath } from '../../../lib/images';
import { wallpapers, type Wallpaper } from '../../../lib/wallpapers';

export function getStaticPaths() {
  return wallpapers().map((w) => ({ params: { id: w.id }, props: { w } }));
}

export const GET: APIRoute<{ w: Wallpaper }> = async ({ props: { w } }) =>
  new Response(new Uint8Array(await card({ title: w.title, line: 'A phonto wallpaper on Pinakothiki', image: previewPath(w.id) })), { headers: { 'Content-Type': 'image/jpeg' } });
