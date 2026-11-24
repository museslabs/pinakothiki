// @ts-check
import { defineConfig, fontProviders } from 'astro/config';
import tailwindcss from '@tailwindcss/vite';
import sitemap from '@astrojs/sitemap';

// A fully static site: every page, the gallery's index.json and every wallpaper's files are
// written at build time, and Pagefind indexes the pages after it (`pnpm build`).
export default defineConfig({
  site: 'https://pinakothiki.museslabs.org',
  // The pages link with a trailing slash, but the files under /packs/ have none
  // (/packs/koi/manifest.toml), and 'always' would make `astro dev` answer them with 404s.
  trailingSlash: 'ignore',
  // Pagefind reads words from the HTML, and compressed HTML runs the words of neighbouring
  // elements together ("tags" "music" became "tagsmusic").
  compressHTML: false,
  integrations: [sitemap()],
  // The faces of museslabs.org, downloaded at build and served from the site. Greek stays
  // listed for the Πινακοθήκη in the header.
  fonts: [
    {
      provider: fontProviders.google(),
      name: 'Literata',
      cssVariable: '--font-literata',
      weights: ['300 700'],
      styles: ['normal', 'italic'],
      subsets: ['latin', 'latin-ext', 'greek', 'greek-ext'],
      fallbacks: ['ui-serif', 'Georgia', 'Times New Roman', 'serif'],
      options: { experimental: { variableAxis: { opsz: [[7, 72]] } } },
    },
    {
      provider: fontProviders.google(),
      name: 'DM Mono',
      cssVariable: '--font-dm-mono',
      weights: [400, 500],
      styles: ['normal'],
      subsets: ['latin', 'latin-ext'],
      fallbacks: ['ui-monospace', 'SFMono-Regular', 'Menlo', 'monospace'],
    },
  ],
  // Code blocks take the site's own colors, which follow its theme, rather than Shiki's.
  markdown: { syntaxHighlight: false },
  image: {
    // The previews sit next to their wallpapers, outside src/.
    service: { entrypoint: 'astro/assets/services/sharp' },
  },
  vite: {
    plugins: [tailwindcss()],
  },
});
