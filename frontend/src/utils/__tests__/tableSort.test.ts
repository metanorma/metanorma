import { describe, it, expect } from 'vitest'
import {
  cellText,
  compareSortValues,
  headerSortColumns,
  isSortableTable,
  parseNumericValue,
  sortRows,
} from '../tableSort'
import type { MirrorBlockNode } from '@/stores/documentStore'

function textCell(text: string, attrs?: Record<string, any>): MirrorBlockNode {
  return { type: 'table_cell', attrs, content: [{ type: 'text', text }] }
}

function row(...cells: MirrorBlockNode[]): MirrorBlockNode {
  return { type: 'table_row', content: cells }
}

describe('isSortableTable', () => {
  it('recognises the explicit flag and the class token', () => {
    expect(isSortableTable({ sortable: true })).toBe(true)
    expect(isSortableTable({ class: 'table-block sortable' })).toBe(true)
    expect(isSortableTable({ class: 'table-block' })).toBe(false)
    expect(isSortableTable({ sortable: false })).toBe(false)
    expect(isSortableTable(undefined)).toBe(false)
  })
})

describe('parseNumericValue and compareSortValues', () => {
  it('parses plain, grouped, signed and percentage numbers', () => {
    expect(parseNumericValue('10')).toBe(10)
    expect(parseNumericValue('1,000.5')).toBe(1000.5)
    expect(parseNumericValue('-3.25')).toBe(-3.25)
    expect(parseNumericValue(' 50 % ')).toBe(50)
    expect(parseNumericValue('ISO 712')).toBeNull()
  })

  it('compares numbers numerically and text case-insensitively', () => {
    expect(compareSortValues('2', '10')).toBeLessThan(0)
    expect(compareSortValues('Zebra', 'apple')).toBeGreaterThan(0)
    expect(compareSortValues('Apple', 'apple')).toBe(0)
  })
})

describe('sortRows', () => {
  it('sorts numerically, keeps empty cells last and is stable', () => {
    const rows = [
      row(textCell(''), textCell('x')),
      row(textCell('10'), textCell('a')),
      row(textCell('2'), textCell('b')),
      row(textCell('2'), textCell('c')),
    ]

    expect(sortRows(rows, 0, 'ascending').map(r => cellText(r.content![1] as MirrorBlockNode)))
      .toEqual(['b', 'c', 'a', 'x'])
    expect(sortRows(rows, 0, 'descending').map(r => cellText(r.content![1] as MirrorBlockNode)))
      .toEqual(['a', 'b', 'c', 'x'])
  })
})

describe('headerSortColumns', () => {
  it('returns leaf headers at their logical column', () => {
    const group = textCell('Group', { colspan: 2 })
    const a = textCell('A')
    const b = textCell('B')
    const c = textCell('C', { rowspan: 2 })
    const columns = headerSortColumns([[group, c], [a, b]])

    expect(columns.get(a)).toBe(0)
    expect(columns.get(b)).toBe(1)
    expect(columns.get(c)).toBe(2)
    expect(columns.has(group)).toBe(false)
  })
})
