// The markdown's bare elements, styled from the wrapper of a page of prose (the submit
// page) through the prose-* variants (global.css). The docs of museslabs.org, as they are. Blocks sit a line apart, and the block under a
// heading, an h3 too, 12px under it. Notes are callouts: a terracotta rule and a mono label.
// A blockquote is quieter: the notes' size in the lightest ink. (A post's epigraph is its
// own component, components/Epigraph.astro.)
// Lists hang a dash or a mono numeral in the margin.
export const prose = [
  'text-[17px] leading-[1.6] text-ink-2 prose-flow:mt-[1lh] prose-under-heading:mt-3',
  'prose-h2:mt-[52px] prose-h2:scroll-mt-6 prose-h2:text-[27px] prose-h2:leading-[1.2] prose-h2:font-[420] prose-h2:tracking-[-0.01em] prose-h2:text-balance prose-h2:text-ink max-[860px]:prose-h2:scroll-mt-16',
  'prose-above-h3:mt-9 prose-h3:scroll-mt-6 prose-h3:text-[19.5px] prose-h3:leading-[1.3] prose-h3:font-[500] prose-h3:text-balance prose-h3:text-ink max-[860px]:prose-h3:scroll-mt-16',
  'prose-strong:font-[560] prose-strong:text-ink prose-em:italic',
  "prose-aside:border-s-2 prose-aside:border-terra prose-aside:py-0.5 prose-aside:pl-4 prose-aside:text-[15.5px] prose-aside:leading-[1.55] prose-aside:*:not-first:mt-[0.6lh] prose-aside:before:block prose-aside:before:font-mono prose-aside:before:text-[12.5px] prose-aside:before:text-terra-ink prose-aside:before:content-['note']",
  'prose-blockquote:text-[15.5px] prose-blockquote:leading-[1.55] prose-blockquote:text-ink-3 prose-blockquote:*:not-first:mt-[0.6lh]',
  "prose-lists:ps-[1.25em] prose-ul:*:relative prose-ul:*:before:absolute prose-ul:*:before:-start-[1.1em] prose-ul:*:before:text-ink-3 prose-ul:*:before:content-['–'] prose-ol:list-decimal prose-ol:*:marker:font-mono prose-ol:*:marker:text-[13px] prose-ol:*:marker:text-ink-3",
  'prose-li:not-first:mt-[0.35lh] prose-li:[&>p+p]:mt-[0.5lh]',
  'prose-code:rounded-[3px] prose-code:bg-paper-2 prose-code:px-[0.32em] prose-code:py-[0.08em] prose-code:font-mono prose-code:text-[0.84em] prose-code:wrap-break-word prose-code:text-ink',
  'prose-kbd:inline-block prose-kbd:min-w-[1.7em] prose-kbd:rounded-[4px] prose-kbd:bg-card prose-kbd:px-[0.4em] prose-kbd:text-center prose-kbd:font-mono prose-kbd:text-[13px] prose-kbd:leading-[1.65] prose-kbd:whitespace-nowrap prose-kbd:text-ink prose-kbd:shadow-raised',
  // Code blocks and tables, which museslabs.org draws with its own components.
  'prose-flow:[&>pre]:mt-[1lh] [&>pre]:overflow-x-auto [&>pre]:rounded-md [&>pre]:bg-paper-2 [&>pre]:px-4 [&>pre]:py-3.5 [&>pre]:font-mono [&>pre]:text-[13.5px] [&>pre]:leading-[1.6] [&>pre]:text-ink [&>pre]:inset-ring-hairline [&>pre]:inset-ring-rule',
  '[&_table]:w-full [&_table]:text-[15.5px] [&_th]:border-b-hairline [&_th]:border-rule-2 [&_th]:py-2 [&_th]:pe-4 [&_th]:text-start [&_th]:font-mono [&_th]:text-[12.5px] [&_th]:font-normal [&_th]:text-ink-3 [&_td]:border-b-hairline [&_td]:border-rule [&_td]:py-2 [&_td]:pe-4 [&_td]:align-top [&_td:first-child]:font-mono [&_td:first-child]:text-[14px] [&_td:first-child]:text-ink',
].join(' ');
