import { describe, expect, it } from 'vitest'
import type { NavigationEntry } from '@/site/types'
import {
  countRoutableEntries,
  documentTypeInfo,
  filterNavigationEntries,
  groupNavigationChildren,
  identifierParts,
  isNumericBadge,
  navigationBadge,
  navigationGroupLabel,
  navigationMetaItems,
} from '@/site/utils/navigation'

const applicationNote: NavigationEntry = {
  label: 'PDF 2.0 Application Note 001: Usage of Black Point Compensation',
  title: 'PDF 2.0 Application Note 001: Usage of Black Point Compensation',
  route: '/part/document-an-pdf20-001.html',
  kind: 'document',
  doctype: 'application-note',
  identifier: 'PDFa AN 001:2018 (1.0.0)',
  status: 'published',
  edition: '1',
  date: '2018-09-17',
  children: [],
}

const bestPractice: NavigationEntry = {
  label: 'Best Practice Guide',
  title: 'Best Practice Guide',
  route: '/part/document-bpg-001.html',
  kind: 'document',
  doctype: 'best-practice-guide',
  identifier: 'PDFa BPG 001:2023 (1.1.0)',
  status: 'published',
  edition: '1.1',
  date: '2023-07-06',
  children: [],
}

const specification: NavigationEntry = {
  label: 'PDF Reference',
  title: 'PDF Reference',
  route: '/part/document-pdf-reference.html',
  kind: 'document',
  doctype: 'specification',
  identifier: 'PDF-REF',
  status: 'draft',
  edition: '1.0',
  children: [
    {
      label: 'Graphics',
      title: 'Graphics',
      route: '/part/section-graphics.html',
      kind: 'section',
      numbering: '1.9',
      children: [],
    },
  ],
}

const tree: NavigationEntry[] = [
  {
    label: 'PDF Association Documents',
    title: 'PDF Association Documents',
    route: '/part/documents.html',
    kind: 'part',
    children: [applicationNote, bestPractice, specification],
  },
]

describe('navigation metadata helpers', () => {
  it('derives type badges and labels from doctype', () => {
    expect(documentTypeInfo('application-note')).toMatchObject({
      short: 'AN',
      label: 'Application Note',
      plural: 'Application Notes',
    })
    expect(documentTypeInfo('best-practice-guide')?.short).toBe('BPG')
    expect(documentTypeInfo('technical-note')?.short).toBe('TN')
    expect(documentTypeInfo('specification')?.short).toBe('SPEC')
    expect(documentTypeInfo(undefined, 'document')?.short).toBe('DOC')
    expect(documentTypeInfo('custom-doc-type')?.short).toBe('CDT')
    expect(navigationBadge(applicationNote)).toBe('AN')
    expect(navigationBadge(specification)).toBe('SPEC')
    expect(navigationBadge(specification.children![0])).toBe('1.9')
    expect(isNumericBadge(specification.children![0])).toBe(true)
    expect(navigationGroupLabel('application-note')).toBe('Application Notes')
  })

  it('parses document identifiers and builds metadata items', () => {
    expect(identifierParts('PDFa AN 001:2018 (1.0.0)')).toEqual({
      code: 'AN 001:2018',
      version: '1.0.0',
    })
    expect(identifierParts('PDF-REF')).toEqual({ code: 'PDF-REF' })

    expect(navigationMetaItems(applicationNote)).toEqual([
      { kind: 'code', text: 'AN 001:2018' },
      { kind: 'version', text: 'v1.0.0' },
      { kind: 'status', text: 'Published', value: 'published' },
    ])
    expect(navigationMetaItems(specification)).toEqual([
      { kind: 'code', text: 'PDF-REF' },
      { kind: 'version', text: 'v1.0' },
      { kind: 'status', text: 'Draft', value: 'draft' },
    ])
  })

  it('groups sibling documents by doctype', () => {
    const groups = groupNavigationChildren([
      applicationNote,
      bestPractice,
      specification,
    ])
    expect(groups.map((group) => [group.key, group.label, group.entries.length]))
      .toEqual([
        ['application-note', 'Application Notes', 1],
        ['best-practice-guide', 'Best Practice Guides', 1],
        ['specification', 'Specifications', 1],
      ])
    expect(groupNavigationChildren([applicationNote])).toEqual([
      { key: null, entries: [applicationNote] },
    ])
  })

  it('filters entries while keeping matching branches and ancestors', () => {
    const byTitle = filterNavigationEntries(tree, 'black point')
    expect(byTitle).toHaveLength(1)
    expect(byTitle[0].children?.map((entry) => entry.title)).toEqual([
      applicationNote.title,
    ])

    const byCode = filterNavigationEntries(tree, 'bpg 001')
    expect(byCode[0].children).toHaveLength(1)
    expect(byCode[0].children?.[0].title).toBe('Best Practice Guide')

    const bySection = filterNavigationEntries(tree, '1.9')
    expect(bySection[0].children).toHaveLength(1)
    expect(bySection[0].children?.[0].title).toBe('PDF Reference')
    expect(bySection[0].children?.[0].children).toHaveLength(1)

    expect(filterNavigationEntries(tree, 'no-such-document')).toEqual([])
  })

  it('counts routable entries across the tree', () => {
    expect(countRoutableEntries(tree)).toBe(5)
  })
})
