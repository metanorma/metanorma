// In-document table of contents: uses the headings recorded in the route
// data chunk (`content.headings`) when present, otherwise derives them from
// the rendered HTML. The SPA must never show an empty rail for a leaf that
// has clause headings, so the derivation also understands Metanorma's
// clause markup (`<div id="A-101"><h2>…`) where the anchor lives on the
// wrapper rather than the heading itself.

import type { ChunkEntry, HeadingItem } from '../types'

const HEADING_SELECTOR = 'h1, h2, h3, h4'
const SKIP_SELECTOR = [
  '.title-section',
  '.doc-title',
  '.document-boilerplate',
  '.boilerplate',
  'nav',
  '.toc',
  '.contents',
  '.footnotes-section',
].join(',')
const CONTENTS_TITLE = /^(?:contents|table of contents|sommaire)$/i

export function headingSlug(text: string): string {
  const slug = text
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
  return slug || 'section'
}

export function uniqueHeadingId(text: string, taken: Set<string>): string {
  const base = headingSlug(text)
  let candidate = base
  let suffix = 2
  while (taken.has(candidate) || (typeof document !== 'undefined' && document.getElementById(candidate))) {
    candidate = `${base}-${suffix}`
    suffix += 1
  }
  return candidate
}

function normalizeText(value: string | null | undefined): string {
  return String(value ?? '').replace(/\s+/g, ' ').trim()
}

function clampLevel(level: number | undefined | null): number {
  const value = Number(level)
  if (!Number.isFinite(value)) return 2
  return Math.min(4, Math.max(1, Math.round(value)))
}

/** Headings recorded by the serializer on `content.headings`. */
export function providedHeadings(entries: ChunkEntry[] | undefined | null): HeadingItem[] {
  const items: HeadingItem[] = []
  const seen = new Set<string>()
  for (const entry of entries ?? []) {
    for (const heading of entry.content?.headings ?? []) {
      const id = String(heading.id ?? '').trim()
      const text = normalizeText(heading.text)
      if (!id || !text || seen.has(id)) continue
      seen.add(id)
      items.push({ id, text, level: clampLevel(heading.level) })
    }
  }
  return normalizeLevels(items)
}

/**
 * Derive headings from one rendered `.entry-content` element. When the
 * content has a `.main-section` block (Metanorma document body) only
 * headings inside it are candidates, so the cover title block never
 * pollutes the rail; clause-level h1 headings are accepted only there when
 * they carry a wrapper anchor (`<div id="A-101">`).
 */
export function headingsFromElement(
  content: HTMLElement,
  taken: Set<string>,
): HeadingItem[] {
  const main = content.querySelector<HTMLElement>('.main-section')
  const scope = main ?? content
  const nodes = Array.from(scope.querySelectorAll<HTMLElement>(HEADING_SELECTOR))
  const items: HeadingItem[] = []
  const seen = new Set<string>()
  for (const node of nodes) {
    const text = normalizeText(node.textContent)
    if (!text || CONTENTS_TITLE.test(text)) continue
    if (node.closest(SKIP_SELECTOR)) continue
    const tag = node.tagName.toLowerCase()
    const anchorNode = node.id
      ? node
      : node.closest<HTMLElement>('[id]')
    const anchored = Boolean(node.id) ||
      (Boolean(anchorNode) && anchorNode !== content && scope.contains(anchorNode as HTMLElement))
    if (tag === 'h1' && !(main && anchored)) continue
    let id = node.id
    if (!id && anchored && anchorNode) id = anchorNode.id
    if (!id) {
      id = uniqueHeadingId(text, taken)
      node.id = id
    }
    if (seen.has(id) || taken.has(id)) continue
    seen.add(id)
    taken.add(id)
    items.push({
      id,
      text,
      level: clampLevel(Number(tag.slice(1))),
    })
  }
  return items
}

export function headingsFromDom(container: HTMLElement | null): HeadingItem[] {
  if (!container) return []
  const taken = new Set<string>()
  const contents = Array.from(
    container.querySelectorAll<HTMLElement>('.entry-content'),
  )
  if (contents.length === 0) {
    const clone = container
    return normalizeLevels(headingsFromElement(clone, taken))
  }
  const items: HeadingItem[] = []
  for (const content of contents) {
    items.push(...headingsFromElement(content, taken))
  }
  return normalizeLevels(items)
}

function normalizeLevels(items: HeadingItem[]): HeadingItem[] {
  if (items.length === 0) return items
  const min = Math.min(...items.map((item) => item.level))
  return items.map((item) => ({
    ...item,
    level: Math.min(4, item.level - min + 2),
  }))
}

/**
 * Collect the in-document contents for the current route: recorded
 * headings first, DOM-derived headings otherwise.
 */
export function collectRouteHeadings(
  container: HTMLElement | null,
  entries: ChunkEntry[] | undefined | null,
): HeadingItem[] {
  const provided = providedHeadings(entries)
  if (provided.length > 0) return provided
  return headingsFromDom(container)
}
