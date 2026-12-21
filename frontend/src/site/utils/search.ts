// Client-side search over the static SiteBundle search index.

import type { SearchDocument } from '../types'

export interface SearchMatch {
  document: SearchDocument
  score: number
}

export function normalizeSearchText(value: string | undefined | null): string {
  return String(value ?? '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/\s+/g, ' ')
    .trim()
}

export function tokenizeQuery(query: string): string[] {
  return normalizeSearchText(query)
    .split(' ')
    .filter((token) => token.length > 0)
}

function scoreDocument(document: SearchDocument, tokens: string[]): number {
  if (tokens.length === 0) return 0
  const title = normalizeSearchText(document.title)
  const headings = normalizeSearchText((document.headings ?? []).join(' '))
  const excerpt = normalizeSearchText(document.excerpt)
  const id = normalizeSearchText(document.id)
  const kind = normalizeSearchText(document.kind)
  const variant = normalizeSearchText(document.variant)
  const haystack = [title, headings, excerpt, id, kind, variant].join(' ')
  if (!tokens.every((token) => haystack.includes(token))) return 0

  let score = 0
  for (const token of tokens) {
    if (title === token) score += 120
    else if (title.startsWith(token)) score += 80
    else if (title.includes(token)) score += 55
    else if (headings.includes(token)) score += 30
    else if (excerpt.includes(token)) score += 12
    else if (id.includes(token)) score += 8
    else score += 1
  }
  score += Math.max(0, 10 - tokens.length)
  return score
}

export function searchDocuments(
  documents: SearchDocument[] | undefined | null,
  query: string,
  limit = 50,
): SearchMatch[] {
  const list = documents ?? []
  const tokens = tokenizeQuery(query)
  if (tokens.length === 0) {
    return list.slice(0, limit).map((document) => ({ document, score: 0 }))
  }
  const matches: SearchMatch[] = []
  for (const document of list) {
    const score = scoreDocument(document, tokens)
    if (score > 0) matches.push({ document, score })
  }
  matches.sort((a, b) => {
    if (b.score !== a.score) return b.score - a.score
    const titleA = normalizeSearchText(a.document.title)
    const titleB = normalizeSearchText(b.document.title)
    if (titleA !== titleB) return titleA.localeCompare(titleB)
    return (a.document.id ?? '').localeCompare(b.document.id ?? '')
  })
  return matches.slice(0, limit)
}

export function splitHighlight(
  text: string | undefined | null,
  tokens: string[],
): Array<{ text: string; match: boolean }> {
  const value = String(text ?? '')
  if (!value || tokens.length === 0) return [{ text: value, match: false }]
  const lower = value.toLowerCase()
  const ranges: Array<[number, number]> = []
  for (const token of tokens) {
    if (!token) continue
    let start = 0
    while (start < lower.length) {
      const index = lower.indexOf(token, start)
      if (index === -1) break
      ranges.push([index, index + token.length])
      start = index + token.length
    }
  }
  if (ranges.length === 0) return [{ text: value, match: false }]
  ranges.sort((a, b) => a[0] - b[0])
  const merged: Array<[number, number]> = []
  for (const range of ranges) {
    const last = merged[merged.length - 1]
    if (last && range[0] <= last[1]) {
      last[1] = Math.max(last[1], range[1])
    } else {
      merged.push([range[0], range[1]])
    }
  }
  const parts: Array<{ text: string; match: boolean }> = []
  let cursor = 0
  for (const [start, end] of merged) {
    if (start > cursor) parts.push({ text: value.slice(cursor, start), match: false })
    parts.push({ text: value.slice(start, end), match: true })
    cursor = end
  }
  if (cursor < value.length) parts.push({ text: value.slice(cursor), match: false })
  return parts
}
