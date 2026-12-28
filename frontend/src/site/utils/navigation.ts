import type { NavigationEntry } from '../types'

export interface DocumentTypeInfo {
  short: string
  label: string
  plural: string
  tone: string
}

export interface NavigationMetaItem {
  kind: 'code' | 'version' | 'status'
  text: string
  value?: string
}

export interface NavigationGroup {
  key: string | null
  label?: string
  entries: NavigationEntry[]
}

const DOCUMENT_TYPES: Record<string, DocumentTypeInfo> = {
  'application-note': {
    short: 'AN',
    label: 'Application Note',
    plural: 'Application Notes',
    tone: 'red',
  },
  'best-practice-guide': {
    short: 'BPG',
    label: 'Best Practice Guide',
    plural: 'Best Practice Guides',
    tone: 'green',
  },
  'technical-note': {
    short: 'TN',
    label: 'Technical Note',
    plural: 'Technical Notes',
    tone: 'gold',
  },
  specification: {
    short: 'SPEC',
    label: 'Specification',
    plural: 'Specifications',
    tone: 'blue',
  },
  'international-standard': {
    short: 'IS',
    label: 'International Standard',
    plural: 'International Standards',
    tone: 'blue',
  },
  'technical-report': {
    short: 'TR',
    label: 'Technical Report',
    plural: 'Technical Reports',
    tone: 'teal',
  },
}

function normalizeQuery(value: string): string {
  return value
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .trim()
}

function humanizeDoctype(doctype: string): string {
  return doctype
    .split(/[-_\s]+/)
    .filter(Boolean)
    .map((word) => word.charAt(0).toUpperCase() + word.slice(1))
    .join(' ')
}

export function documentTypeInfo(
  doctype?: string,
  kind?: string,
): DocumentTypeInfo | null {
  const key = (doctype ?? '').trim().toLowerCase()
  if (key) {
    const known = DOCUMENT_TYPES[key]
    if (known) return known
    const words = key.split(/[-_\s]+/).filter(Boolean)
    const short = words
      .map((word) => word.charAt(0))
      .join('')
      .toUpperCase()
      .slice(0, 4) || key.slice(0, 3).toUpperCase()
    const label = humanizeDoctype(key)
    return { short, label, plural: label, tone: 'neutral' }
  }
  if ((kind ?? '').toLowerCase() === 'document') {
    return { short: 'DOC', label: 'Document', plural: 'Documents', tone: 'neutral' }
  }
  return null
}

export function navigationGroupLabel(doctype?: string): string {
  const key = (doctype ?? '').trim().toLowerCase()
  if (!key) return ''
  return DOCUMENT_TYPES[key]?.plural ?? humanizeDoctype(key)
}

function isNumberedSection(entry: NavigationEntry): boolean {
  const kind = (entry.kind ?? '').toLowerCase()
  return (
    !entry.doctype &&
    (kind === 'section' || kind === 'annex') &&
    Boolean(entry.numbering)
  )
}

export function isNumericBadge(entry: NavigationEntry): boolean {
  return isNumberedSection(entry)
}

export function navigationBadge(entry: NavigationEntry): string {
  const info = documentTypeInfo(entry.doctype, entry.kind)
  if (info) return info.short
  if (isNumberedSection(entry)) return String(entry.numbering)
  return ''
}

export function identifierParts(identifier?: string): {
  code?: string
  version?: string
} {
  let text = (identifier ?? '').trim()
  if (!text) return {}
  let version: string | undefined
  const match = text.match(/\(([^()]+)\)\s*$/)
  if (match) {
    version = match[1].trim()
    text = text.slice(0, match.index).trim()
  }
  text = text.replace(/^PDFa\s+/i, '').trim()
  return { code: text || undefined, version: version || undefined }
}

export function navigationMetaItems(entry: NavigationEntry): NavigationMetaItem[] {
  const items: NavigationMetaItem[] = []
  const { code, version } = identifierParts(entry.identifier)
  if (code) {
    items.push({ kind: 'code', text: code })
  } else if (entry.date) {
    const year = String(entry.date).slice(0, 4)
    if (year) items.push({ kind: 'code', text: year })
  }
  let versionText = version ?? ''
  if (!versionText && entry.edition) versionText = String(entry.edition)
  if (versionText) {
    items.push({
      kind: 'version',
      text: /^v/i.test(versionText) ? versionText : `v${versionText}`,
    })
  }
  if (entry.status) {
    const value = String(entry.status)
    const text = value
      .replace(/[-_]+/g, ' ')
      .split(/\s+/)
      .filter(Boolean)
      .map((word) => word.charAt(0).toUpperCase() + word.slice(1))
      .join(' ')
    if (text) items.push({ kind: 'status', text, value })
  }
  return items
}

export function navigationKindChip(entry: NavigationEntry): string {
  return (entry.kind ?? '').toLowerCase() === 'part' ? 'Part' : ''
}

export function navigationTooltip(entry: NavigationEntry): string {
  const status = (entry.status ?? '')
    .replace(/[-_]+/g, ' ')
    .replace(/\b\w/g, (letter) => letter.toUpperCase())
  return [entry.identifier, entry.date, status]
    .map((value) => (value ?? '').toString().trim())
    .filter(Boolean)
    .join(' · ')
}

export function entrySearchText(entry: NavigationEntry): string {
  const info = documentTypeInfo(entry.doctype, entry.kind)
  return [
    entry.label,
    entry.title,
    entry.identifier,
    entry.doctype,
    info?.label,
    info?.plural,
    entry.numbering,
    entry.date,
    entry.status,
    entry.edition,
    entry.description,
  ]
    .map((value) => (value ?? '').toString().trim())
    .filter(Boolean)
    .join(' ')
    .toLowerCase()
}

export function filterNavigationEntries(
  entries: NavigationEntry[],
  query: string,
): NavigationEntry[] {
  const q = normalizeQuery(query)
  if (!q) return entries
  const result: NavigationEntry[] = []
  for (const entry of entries) {
    if (entrySearchText(entry).includes(q)) {
      result.push(entry)
      continue
    }
    const children = filterNavigationEntries(entry.children ?? [], query)
    if (children.length > 0) {
      result.push({ ...entry, children })
    }
  }
  return result
}

export function countRoutableEntries(entries: NavigationEntry[]): number {
  return entries.reduce((total, entry) => {
    const own = entry.route ? 1 : 0
    return total + own + countRoutableEntries(entry.children ?? [])
  }, 0)
}

// Edition/version tiers are metadata, not navigation nodes: a non-routable
// entry that only repeats its parent's title (or is declared as an edition)
// is removed and its children are hoisted one level up, carrying the edition
// value down so the nav shows S-4 > Parts > Sections.
const GROUP_PLACEHOLDER_KINDS = new Set(['edition', 'version', 'revision'])

function titleKey(value: string | undefined): string {
  return (value ?? '').trim().toLowerCase().replace(/\s+/g, ' ')
}

export function isNavigationGroupPlaceholder(
  entry: NavigationEntry,
  parentTitle?: string,
): boolean {
  if (entry.route) return false
  if ((entry.children ?? []).length === 0) return false
  const kind = (entry.kind ?? '').toLowerCase()
  if (GROUP_PLACEHOLDER_KINDS.has(kind)) return true
  const key = titleKey(entry.label || entry.title)
  return key !== '' && key === titleKey(parentTitle)
}

export function compactNavigationEntries(
  entries: NavigationEntry[] | undefined | null,
  parentTitle?: string,
): NavigationEntry[] {
  const result: NavigationEntry[] = []
  for (const entry of entries ?? []) {
    const children = compactNavigationEntries(entry.children, entry.label || entry.title)
    if (isNavigationGroupPlaceholder(entry, parentTitle)) {
      for (const child of children) {
        result.push(entry.edition && !child.edition ? { ...child, edition: entry.edition } : child)
      }
      continue
    }
    result.push(children === (entry.children ?? []) ? entry : { ...entry, children })
  }
  return result
}

export function groupNavigationChildren(
  children: NavigationEntry[],
): NavigationGroup[] {
  if (children.length === 0) return []
  const groupable =
    children.length > 1 &&
    children.every(
      (child) =>
        (child.kind ?? '').toLowerCase() === 'document' &&
        (child.doctype ?? '').trim() !== '',
    )
  if (!groupable) return [{ key: null, entries: children }]
  const groups: NavigationGroup[] = []
  for (const child of children) {
    const key = (child.doctype ?? '').trim().toLowerCase()
    const label = navigationGroupLabel(child.doctype)
    const last = groups[groups.length - 1]
    if (last && last.key === key) last.entries.push(child)
    else groups.push({ key, label, entries: [child] })
  }
  return groups
}
