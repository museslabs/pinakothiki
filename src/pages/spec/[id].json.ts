// /spec/<id>.json: a wallpaper as the live preview runs it (lib/phonto-gl.ts). The preview
// fetches it when it comes near the screen, so the shaders aren't in the page's HTML.
import type { APIRoute } from 'astro';
import { specOf, wallpaper, wallpapers } from '../../lib/wallpapers';

export function getStaticPaths() {
  return wallpapers().map((w) => ({ params: { id: w.id } }));
}

export const GET: APIRoute = ({ params }) =>
  new Response(JSON.stringify(specOf(wallpaper(params.id!))), { headers: { 'Content-Type': 'application/json' } });
