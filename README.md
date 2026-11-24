# Pinakothiki

<i lang="el">Πινακοθήκη</i> means a gallery of paintings. Pinakothiki is the gallery of interactive wallpapers for [phonto](https://github.com/museslabs/phonto), at [pinakothiki.museslabs.org](https://pinakothiki.museslabs.org). Each wallpaper has a page that plays it in the browser.

```sh
phonto pinakothiki:koi   # try a wallpaper
phonto install koi       # keep it
```

[Pinakothiki](https://museslabs.org/docs/phonto/pinakothiki/) in the phonto docs has the other commands.

## Adding a wallpaper

To add a wallpaper, open a pull request. We review each wallpaper like code. [CONTRIBUTING.md](CONTRIBUTING.md) has the rules, and the site shows them at [/submit/](https://pinakothiki.museslabs.org/submit/).

## The site

Pinakothiki is a static [Astro](https://astro.build) site, with no server and no database. Each wallpaper is a folder in `wallpapers/`.

```sh
pnpm install
pnpm dev       # the site at http://localhost:4321
pnpm build     # the site in dist/, with the search index
pnpm preview   # serves dist/
```

`pnpm build` reads every wallpaper, and stops with a list of the problems that it finds. `pnpm dev` has no search index. To try the search, run `pnpm build`, then `pnpm preview`.

phonto reads `/index.json`, the list of the wallpapers and their files. It downloads each file from `/packs/<id>/<path>`.

`.github/workflows/check.yml` builds each pull request. Dokploy deploys `main` from the `Dockerfile`: Node builds the site, and nginx serves `dist/` with `nginx.conf`.

## Licenses

The code of the site is under GPL-3.0-or-later, like phonto. See [LICENSE](LICENSE). Each wallpaper is under the license in its `wallpaper.toml`, and belongs to the person who made it.
