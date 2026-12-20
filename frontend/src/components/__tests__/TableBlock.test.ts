import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import TableBlock from '../blocks/TableBlock.vue'
import type { MirrorBlockNode } from '@/stores/documentStore'

function textCell(text: string, attrs?: Record<string, any>): MirrorBlockNode {
  return {
    type: 'table_cell',
    attrs,
    content: [{ type: 'text', text }],
  }
}

function row(...cells: MirrorBlockNode[]): MirrorBlockNode {
  return { type: 'table_row', content: cells }
}

function tableBlock(options: {
  headers: MirrorBlockNode[]
  rows: MirrorBlockNode[]
  attrs?: Record<string, any>
}): MirrorBlockNode {
  return {
    type: 'table',
    attrs: { id: 'table-1', title: 'Table 1', ...options.attrs },
    content: [
      { type: 'table_head', content: [row(...options.headers)] },
      { type: 'table_body', content: options.rows },
    ],
  }
}

function mountTable(block: MirrorBlockNode) {
  return mount(TableBlock, { props: { block } })
}

function firstColumn(wrapper: ReturnType<typeof mountTable>): string[] {
  return wrapper
    .findAll('tbody tr')
    .map(row => row.find('td').text().trim())
}

describe('TableBlock sorting', () => {
  it('leaves non-sortable tables unchanged', () => {
    const block = tableBlock({
      headers: [textCell('Name', { colspan: 2 }), textCell('Value')],
      rows: [
        row(textCell('Zebra', { colspan: 2 }), textCell('10')),
        row(textCell('apple'), textCell('x'), textCell('2')),
      ],
    })
    const wrapper = mountTable(block)

    expect(wrapper.findAll('th button')).toHaveLength(0)
    expect(wrapper.findAll('th').every(th => th.attributes('aria-sort') === undefined)).toBe(true)
    expect(wrapper.find('th').attributes('colspan')).toBe('2')
    expect(firstColumn(wrapper)).toEqual(['Zebra', 'apple'])
  })

  it('renders accessible sort buttons and sorts when attrs.sortable is true', async () => {
    const block = tableBlock({
      attrs: { sortable: true, class: 'table-block sortable' },
      headers: [textCell('Name'), textCell('Count')],
      rows: [
        row(textCell('Zebra'), textCell('10')),
        row(textCell('apple'), textCell('2')),
        row(textCell('Banana'), textCell('1,000')),
      ],
    })
    const wrapper = mountTable(block)

    const buttons = wrapper.findAll('th button')
    expect(buttons).toHaveLength(2)
    expect(buttons.every(button => button.attributes('type') === 'button')).toBe(true)
    expect(wrapper.findAll('th').map(th => th.attributes('aria-sort'))).toEqual(['none', 'none'])

    await buttons[1].trigger('click')
    expect(firstColumn(wrapper)).toEqual(['apple', 'Zebra', 'Banana'])
    expect(wrapper.findAll('th').map(th => th.attributes('aria-sort'))).toEqual(['none', 'ascending'])

    await buttons[1].trigger('click')
    expect(firstColumn(wrapper)).toEqual(['Banana', 'Zebra', 'apple'])
    expect(wrapper.findAll('th').map(th => th.attributes('aria-sort'))).toEqual(['none', 'descending'])

    await buttons[0].trigger('click')
    expect(firstColumn(wrapper)).toEqual(['apple', 'Banana', 'Zebra'])
    expect(wrapper.findAll('th').map(th => th.attributes('aria-sort'))).toEqual(['ascending', 'none'])
  })

  it('treats a sortable class token as the sortable signal', () => {
    const block = tableBlock({
      attrs: { class: 'table-block sortable' },
      headers: [textCell('Name')],
      rows: [row(textCell('B')), row(textCell('A'))],
    })
    const wrapper = mountTable(block)

    expect(wrapper.findAll('th button')).toHaveLength(1)
    expect(wrapper.find('th').attributes('aria-sort')).toBe('none')
  })

  it('supports Enter and Space keyboard activation', async () => {
    const block = tableBlock({
      attrs: { sortable: true },
      headers: [textCell('Name'), textCell('Count')],
      rows: [row(textCell('B'), textCell('20')), row(textCell('A'), textCell('3'))],
    })
    const wrapper = mountTable(block)
    const countButton = wrapper.findAll('th button')[1]

    await countButton.trigger('keydown', { key: 'Enter' })
    expect(firstColumn(wrapper)).toEqual(['A', 'B'])
    expect(wrapper.findAll('th')[1].attributes('aria-sort')).toBe('ascending')

    await countButton.trigger('keydown', { key: ' ' })
    expect(firstColumn(wrapper)).toEqual(['B', 'A'])
    expect(wrapper.findAll('th')[1].attributes('aria-sort')).toBe('descending')
  })

  it('preserves colspan/rowspan attributes and sorts using logical columns', async () => {
    const block = tableBlock({
      attrs: { sortable: true },
      headers: [textCell('Name', { colspan: 2 }), textCell('Value')],
      rows: [
        row(textCell('Zebra', { colspan: 2 }), textCell('20')),
        row(textCell('apple', { colspan: 2 }), textCell('3')),
      ],
    })
    const wrapper = mountTable(block)

    expect(wrapper.find('th').attributes('colspan')).toBe('2')
    const valueButton = wrapper.findAll('th button')[1]
    await valueButton.trigger('click')

    expect(firstColumn(wrapper)).toEqual(['apple', 'Zebra'])
    const bodyCells = wrapper.findAll('tbody td')
    expect(bodyCells.filter(cell => cell.attributes('colspan') === '2')).toHaveLength(2)
  })

  it('disables sorting when body rows contain rowspans to keep the structure intact', () => {
    const block = tableBlock({
      attrs: { sortable: true },
      headers: [textCell('Name'), textCell('Value')],
      rows: [
        row(textCell('Group', { rowspan: 2 }), textCell('20')),
        row(textCell('3')),
      ],
    })
    const wrapper = mountTable(block)

    expect(wrapper.findAll('th button')).toHaveLength(0)
    expect(wrapper.find('td').attributes('rowspan')).toBe('2')
    expect(firstColumn(wrapper)).toEqual(['Group', '3'])
  })

  it('maps multi-row headers to their leaf logical columns', async () => {
    const block: MirrorBlockNode = {
      type: 'table',
      attrs: { id: 'table-1', sortable: true },
      content: [
        {
          type: 'table_head',
          content: [
            row(textCell('Group', { colspan: 2 }), textCell('C', { rowspan: 2 })),
            row(textCell('A'), textCell('B')),
          ],
        },
        {
          type: 'table_body',
          content: [
            row(textCell('x'), textCell('9'), textCell('20')),
            row(textCell('y'), textCell('1'), textCell('3')),
          ],
        },
      ],
    }
    const wrapper = mountTable(block)

    const buttons = wrapper.findAll('th button')
    expect(buttons).toHaveLength(3)
    const cButton = wrapper.findAll('th')
      .find(th => th.text().includes('C'))!
      .find('button')
    await cButton.trigger('click')

    expect(wrapper.findAll('tbody tr').map(r => r.findAll('td')[2].text().trim())).toEqual(['3', '20'])
  })
})
