import type { APIRoute } from 'astro';
import { card } from '../og/card';
import { previewPath } from '../lib/images';
import { wallpapers } from '../lib/wallpapers';

export const GET: APIRoute = async () => {
  const all = wallpapers();
  const jpeg = await card({ title: 'Interactive wallpapers for phonto', line: `Pinakothiki, a gallery of ${all.length} wallpapers`, image: previewPath(all[0].id) });
  return new Response(new Uint8Array(jpeg), { headers: { 'Content-Type': 'image/jpeg' } });
};
