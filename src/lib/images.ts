// The preview images, through Astro's image pipeline: they live beside their wallpapers,
// and each page gets them resized and in modern formats. A preview must be a 16:9
// screenshot at least 1280 wide; anything else fails the build.
import type { ImageMetadata } from 'astro';
import { join } from 'node:path';

const files = import.meta.glob<{ default: ImageMetadata }>('/wallpapers/*/preview.{webp,png,jpg,jpeg}', { eager: true });
const file = (id: string) => Object.keys(files).find((k) => k.startsWith(`/wallpapers/${id}/`));

export const previewPath = (id: string) => join(process.cwd(), file(id)!);

export function previewImage(id: string): ImageMetadata {
  const key = file(id);
  if (!key) throw new Error(`wallpapers/${id}: no preview image`);
  const image = files[key].default;
  if (image.width < 1280 || Math.abs(image.width / image.height - 16 / 9) > 0.02) {
    throw new Error(`wallpapers/${id}: the preview is ${image.width}x${image.height}; it must be 16:9 and at least 1280x720`);
  }
  return image;
}
