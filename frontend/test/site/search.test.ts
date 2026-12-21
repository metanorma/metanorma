import { describe, it, expect } from 'vitest'
import {
  normalizeSearchText,
  searchDocuments,
  splitHighlight,
  tokenizeQuery,
} from '@/site/utils/search'
import type { SearchDocument } from '@/site/types'

const documents: SearchDocument[] = [
  {
    id: 'overview',
    route: '/docs/overview.html',
    title: 'Overview',
    kind: 'clause',
    headings: ['Introduction', 'Purpose'],
    excerpt: 'Introduces the lantern atlas.',
  },
  {
    id: 'details',
    route: '/docs/details.html',
    title: 'Lantern Details',
    kind: 'clause',
    headings: ['Atlas parts'],
    excerpt: 'Detailed assembly instructions.',
  },
  {
    id: 'history',
    route: '/docs/history.html',
    title: 'History',
    kind: 'annex',
    headings: ['Origins'],
    excerpt: 'How the lantern was used at sea.',
  },
]

describe('search utilities', () => {
  it('normalizes and tokenizes text', () => {
    expect(normalizeSearchText('  Café  AU   LAIT ')).toBe('cafe au lait')
    expect(tokenizeQuery('Café  au')).toEqual(['cafe', 'au'])
    expect(tokenizeQuery('   ')).toEqual([])
  })

  it('ranks title matches ahead of heading and excerpt matches', () => {
    const results = searchDocuments(documents, 'lantern')
    expect(results.map((r) => r.document.id)).toEqual(['details', 'history', 'overview'])
    const atlas = searchDocuments(documents, 'atlas')
    expect(atlas[0]?.document.id).toBe('details')
    expect(atlas.map((r) => r.document.id)).toContain('overview')
  })

  it('requires all tokens to match', () => {
    expect(searchDocuments(documents, 'lantern sea').map((r) => r.document.id)).toEqual(['history'])
    expect(searchDocuments(documents, 'lantern nonexistent')).toEqual([])
  })

  it('matches diacritics-insensitively', () => {
    expect(searchDocuments(documents, 'cafe')).toEqual([])
    const accented: SearchDocument[] = [
      { id: 'cafe', route: '/cafe', title: 'Café' },
    ]
    expect(searchDocuments(accented, 'cafe').map((r) => r.document.id)).toEqual(['cafe'])
  })

  it('returns the initial page list for an empty query', () => {
    expect(searchDocuments(documents, '').map((r) => r.document.id)).toEqual([
      'overview',
      'details',
      'history',
    ])
    expect(searchDocuments(documents, '', 2)).toHaveLength(2)
  })

  it('splits highlighted ranges', () => {
    expect(splitHighlight('Lantern atlas', ['lantern'])).toEqual([
      { text: 'Lantern', match: true },
      { text: ' atlas', match: false },
    ])
    expect(splitHighlight('Atlas and atlas', ['atlas'])).toEqual([
      { text: 'Atlas', match: true },
      { text: ' and ', match: false },
      { text: 'atlas', match: true },
    ])
    expect(splitHighlight('Nothing', ['xyz'])).toEqual([{ text: 'Nothing', match: false }])
  })
})
