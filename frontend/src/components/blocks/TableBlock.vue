<template>
  <div :id="block.attrs?.id" class="mb-4">
    <div v-if="block.attrs?.title" class="text-sm font-semibold muted-text mb-1">
      {{ block.attrs.title }}
    </div>
    <div class="table-scroll-wrapper">
      <table class="w-full border-collapse text-sm">
        <thead v-for="section in headSections" :key="section.key">
          <tr v-for="row in section.rows" :key="row.key" class="border-b-2 border-ebook-border">
            <th v-for="cell in row.cells" :key="cell.key"
                class="px-3 py-2 text-left font-semibold ebook-text border border-ebook-border"
                :colspan="cell.node.attrs?.colspan"
                :rowspan="cell.node.attrs?.rowspan"
                :aria-sort="cellAriaSort(cell.node)">
              <template v-if="isSortableHeaderCell(cell.node)">
                <button
                  type="button"
                  class="sort-button"
                  @click="activateSort(cell.node)"
                  @keydown="onSortKeydown($event, cell.node)"
                >
                  <span class="sort-label"><MirrorRenderer :blocks="cell.node.content || []" /></span>
                  <span class="sort-indicator" aria-hidden="true">{{ sortIndicator(cell.node) }}</span>
                </button>
              </template>
              <template v-else>
                <MirrorRenderer :blocks="cell.node.content || []" />
              </template>
            </th>
          </tr>
        </thead>
        <tbody v-for="section in bodySections" :key="section.key">
          <tr v-for="row in section.rows" :key="row.key" class="table-row border-b border-ebook-border">
            <td v-for="cell in row.cells" :key="cell.key"
                class="px-3 py-2 ebook-text border border-ebook-border"
                :colspan="cell.node.attrs?.colspan"
                :rowspan="cell.node.attrs?.rowspan">
              <MirrorRenderer :blocks="cell.node.content || []" />
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import type { MirrorBlockNode } from '@/stores/documentStore'
import MirrorRenderer from '@/components/MirrorRenderer.vue'
import {
  blockChildren,
  hasRowSpan,
  headerSortColumns,
  isSortableTable,
  sortRows,
  type SortDirection,
} from '@/utils/tableSort'

const props = defineProps<{ block: MirrorBlockNode }>()

interface CellView {
  key: number
  node: MirrorBlockNode
}

interface RowView {
  key: string | number
  cells: CellView[]
}

interface SectionView {
  key: string
  rows: RowView[]
}

function toRowViews(
  rows: MirrorBlockNode[],
  keyFor: (row: MirrorBlockNode, index: number) => string | number,
): RowView[] {
  return rows.map((row, index) => ({
    key: keyFor(row, index),
    cells: blockChildren(row).map((node, ci) => ({ key: ci, node })),
  }))
}

const headSections = computed<SectionView[]>(() =>
  (props.block.content || [])
    .filter(section => section.type === 'table_head')
    .map((section, si) => ({
      key: `h${si}`,
      rows: toRowViews(blockChildren(section), (_row, ri) => ri),
    })),
)

const rawBodySections = computed(() =>
  (props.block.content || [])
    .filter(section => section.type === 'table_body')
    .map((section, si) => ({
      key: `b${si}`,
      rows: blockChildren(section),
    })),
)

const headerColumns = computed(() => {
  const rows = headSections.value.flatMap(section =>
    section.rows.map(row => row.cells.map(cell => cell.node)),
  )
  return headerSortColumns(rows)
})

const sortable = computed(() => isSortableTable(props.block.attrs))

const sortState = ref<{ column: number | null; direction: SortDirection }>({
  column: null,
  direction: 'ascending',
})

watch(() => props.block, () => {
  sortState.value = { column: null, direction: 'ascending' }
})

const sortEnabled = computed(() =>
  sortable.value &&
  headerColumns.value.size > 0 &&
  rawBodySections.value.length > 0 &&
  !rawBodySections.value.some(section => hasRowSpan(section.rows)),
)

const bodySections = computed<SectionView[]>(() => {
  const { column, direction } = sortState.value
  return rawBodySections.value.map(section => {
    const rows = sortEnabled.value && column !== null
      ? sortRows(section.rows, column, direction)
      : section.rows
    const indexByRow = new Map(section.rows.map((row, index) => [row, index] as const))
    return {
      key: section.key,
      rows: toRowViews(rows, (row, index) =>
        (row.attrs?.id as string | number | undefined) ?? indexByRow.get(row) ?? index,
      ),
    }
  })
})

function isSortableHeaderCell(cell: MirrorBlockNode): boolean {
  return sortEnabled.value && headerColumns.value.has(cell)
}

function cellAriaSort(cell: MirrorBlockNode): SortDirection | 'none' | undefined {
  if (!isSortableHeaderCell(cell)) return undefined
  const column = headerColumns.value.get(cell)
  if (column !== undefined && sortState.value.column === column) {
    return sortState.value.direction
  }
  return 'none'
}

function sortIndicator(cell: MirrorBlockNode): string {
  const column = headerColumns.value.get(cell)
  if (column === undefined || sortState.value.column !== column) return '↕'
  return sortState.value.direction === 'ascending' ? '▲' : '▼'
}

function activateSort(cell: MirrorBlockNode): void {
  if (!isSortableHeaderCell(cell)) return
  const column = headerColumns.value.get(cell)
  if (column === undefined) return
  if (sortState.value.column === column) {
    sortState.value = {
      column,
      direction: sortState.value.direction === 'ascending' ? 'descending' : 'ascending',
    }
  } else {
    sortState.value = { column, direction: 'ascending' }
  }
}

function onSortKeydown(event: KeyboardEvent, cell: MirrorBlockNode): void {
  if (event.key === 'Enter' || event.key === ' ') {
    event.preventDefault()
    activateSort(cell)
  }
}
</script>

<style scoped>
.ebook-text { color: var(--ebook-text); }
.muted-text { color: var(--ebook-text-muted); }
.border-ebook-border { border-color: var(--ebook-border); }
.table-scroll-wrapper { overflow-x: auto; -webkit-overflow-scrolling: touch; border-radius: 6px; border: 1px solid var(--ebook-border); }
.table-scroll-wrapper table { min-width: 400px; }
.table-scroll-wrapper thead th { position: sticky; top: 0; background: var(--ebook-bg-secondary); z-index: 1; }
.table-row:nth-child(even) { background: color-mix(in srgb, var(--ebook-text) 3%, var(--ebook-bg)); }
.sort-button {
  display: inline-flex;
  align-items: center;
  gap: 0.25rem;
  width: 100%;
  padding: 0;
  border: 0;
  background: transparent;
  color: inherit;
  font: inherit;
  text-align: inherit;
  cursor: pointer;
}
.sort-button:focus-visible { outline: 2px solid currentColor; outline-offset: 2px; }
.sort-label { flex: 1 1 auto; }
.sort-indicator { flex: none; font-size: 0.75em; opacity: 0.6; }
.sort-button:hover .sort-indicator { opacity: 1; }
</style>
