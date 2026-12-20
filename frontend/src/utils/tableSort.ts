import type { MirrorBlockNode, MirrorTextNode } from '@/stores/documentStore'

export type SortDirection = 'ascending' | 'descending'

type NodeLike = MirrorBlockNode | MirrorTextNode | undefined | null

const collator = new Intl.Collator(undefined, {
  numeric: true,
  sensitivity: 'base',
})

const NUMERIC_RE =
  /^[+-]?(?:(?:\d{1,3}(?:[,\s]\d{3})+|\d+)(?:\.\d+)?|\.\d+)\s*%?$/

/**
 * A table is sortable when the mirror handler (or a test fixture) gives it
 * either an explicit `sortable` flag or a `sortable` class token.
 */
export function isSortableTable(attrs?: Record<string, any>): boolean {
  if (!attrs) return false
  if (attrs.sortable === true || attrs.sortable === 'true' || attrs.sortable === '') {
    return true
  }
  const className = typeof attrs.class === 'string' ? attrs.class : attrs.class_attr
  return typeof className === 'string' && className.split(/\s+/).includes('sortable')
}

function rawSpan(value: unknown): number {
  const parsed = parseInt(String(value ?? ''), 10)
  return Number.isNaN(parsed) ? 1 : parsed
}

export function columnSpan(attrs?: Record<string, any>): number {
  const span = rawSpan(attrs?.colspan)
  return span > 0 ? span : 1
}

export function blockChildren(node: MirrorBlockNode): MirrorBlockNode[] {
  return (node.content || []).filter(
    (child): child is MirrorBlockNode =>
      typeof child === 'object' && child !== null && 'content' in child,
  )
}

function hasRowSpanCell(cell: MirrorBlockNode): boolean {
  const span = rawSpan(cell.attrs?.rowspan)
  return span === 0 || span > 1
}

export function hasRowSpan(rows: MirrorBlockNode[]): boolean {
  return rows.some(row => blockChildren(row).some(hasRowSpanCell))
}

function extractNodeText(node: NodeLike): string {
  if (!node) return ''
  if ('text' in node) {
    return typeof node.text === 'string' ? node.text : ''
  }
  if (!Array.isArray(node.content)) return ''
  return node.content
    .map(extractNodeText)
    .filter(Boolean)
    .join(' ')
}

export function cellText(cell: MirrorBlockNode): string {
  return extractNodeText(cell).replace(/\s+/g, ' ').trim()
}

export function parseNumericValue(text: string): number | null {
  const trimmed = text.trim()
  if (!trimmed || !NUMERIC_RE.test(trimmed)) return null
  const cleaned = trimmed.replace(/%$/, '').replace(/[,\s]/g, '')
  const value = Number(cleaned)
  return Number.isFinite(value) ? value : null
}

export function compareSortValues(a: string, b: string): number {
  const aNumber = parseNumericValue(a)
  const bNumber = parseNumericValue(b)
  if (aNumber !== null && bNumber !== null) {
    if (aNumber < bNumber) return -1
    if (aNumber > bNumber) return 1
    return 0
  }
  return collator.compare(a, b)
}

function cellAtColumn(row: MirrorBlockNode, column: number): MirrorBlockNode | undefined {
  let col = 0
  for (const cell of blockChildren(row)) {
    const span = columnSpan(cell.attrs)
    if (column >= col && column < col + span) return cell
    col += span
  }
  return undefined
}

export function rowSortValue(row: MirrorBlockNode, column: number): string {
  const cell = cellAtColumn(row, column)
  return cell ? cellText(cell) : ''
}

export function sortRows(
  rows: MirrorBlockNode[],
  column: number,
  direction: SortDirection,
): MirrorBlockNode[] {
  const multiplier = direction === 'descending' ? -1 : 1
  return rows
    .map((row, index) => ({ row, index, value: rowSortValue(row, column) }))
    .sort((a, b) => {
      const aEmpty = a.value === ''
      const bEmpty = b.value === ''
      if (aEmpty !== bEmpty) return aEmpty ? 1 : -1
      const comparison = compareSortValues(a.value, b.value) * multiplier
      return comparison !== 0 ? comparison : a.index - b.index
    })
    .map(entry => entry.row)
}

/**
 * Returns the leaf header cells that can sort a logical column. The grid
 * accounts for colspan/rowspan so multi-row headers map to the right columns.
 */
export function headerSortColumns(rows: MirrorBlockNode[][]): Map<MirrorBlockNode, number> {
  const result = new Map<MirrorBlockNode, number>()
  if (rows.length === 0) return result

  const occupied: boolean[][] = rows.map(() => [])
  const placements: {
    cell: MirrorBlockNode
    row: number
    col: number
    rowspan: number
  }[] = []

  rows.forEach((cells, rowIndex) => {
    let col = 0
    for (const cell of cells) {
      while (occupied[rowIndex][col]) col++
      const colspan = columnSpan(cell.attrs)
      const rawRowSpan = rawSpan(cell.attrs?.rowspan)
      const remainingRows = rows.length - rowIndex
      const rowspan = Math.min(
        rawRowSpan > 0 ? rawRowSpan : remainingRows,
        remainingRows,
      )
      for (let r = rowIndex; r < rowIndex + rowspan; r++) {
        if (!occupied[r]) occupied[r] = []
        for (let c = col; c < col + colspan; c++) occupied[r][c] = true
      }
      placements.push({ cell, row: rowIndex, col, rowspan })
      col += colspan
    }
  })

  const lastRow = rows.length - 1
  for (const placement of placements) {
    const coversLastRow =
      placement.row <= lastRow &&
      placement.row + placement.rowspan - 1 >= lastRow
    if (coversLastRow && !result.has(placement.cell)) {
      result.set(placement.cell, placement.col)
    }
  }

  return result
}
