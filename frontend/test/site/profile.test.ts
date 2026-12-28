import { afterEach, describe, expect, it } from 'vitest'
import {
  brandVariables,
  findNavigationEntry,
  luminance,
  modeVariables,
  normalizeModes,
  resolveBranding,
  variablesToCss,
} from '@/site/utils/profile'
import { collectRouteHeadings, headingsFromDom } from '@/site/utils/headings'
import { compactNavigationEntries } from '@/site/utils/navigation'
import { buildSiteBundle } from './fixtures'

const IHO_PALETTE = {
  primary: '#05164D',
  accent: '#00AAA9',
  accent_deep: '#008887',
  primary_light: '#eaf5f5',
  accent_light: '#e0f7f6',
  warm: '#FEDC5B',
  warm_light: '#fff9e6',
  gradient: 'linear-gradient(135deg, #03103a 0%, #05164D 50%, #00AAA9 100%)',
}

const IHO_PROFILE = {
  id: 'iho',
  title: 'IHO S-4',
  tagline: 'Regulations for International (INT) Charts',
  brand: {
    name: 'International Hydrographic Organization',
    publisher: 'IHO',
    url: 'https://iho.int',
    logo: { file: 'iho-logo.svg', alt: 'IHO' },
  },
  palette: IHO_PALETTE,
  typography: {
    font_body: 'Source Serif 4',
    font_sans: 'Source Sans 3',
    font_mono: 'Source Code Pro',
    font_url: 'https://fonts.googleapis.com/css2?family=Source+Sans+3',
  },
  labels: { on_this_page: 'Clauses', previous: 'Back', next: 'Forward' },
  search: { placeholder: 'Search S-4…', minimum_query_length: 2 },
  theme: { modes: ['light', 'dark', 'sepia', 'oled'], default_mode: 'light' },
  accessibility: { reduced_motion: true, minimum_contrast_ratio: 4.5 },
}

function ihoBundle() {
  return buildSiteBundle({
    site_profile: IHO_PROFILE,
    assets: [
      { path: 'assets/app.iife.js', kind: 'script', media_type: 'text/javascript' },
      { path: 'assets/profile/iho-logo.svg', kind: 'image', media_type: 'image/svg+xml' },
    ],
  })
}

afterEach(() => {
  document.head.innerHTML = ''
  document.documentElement.removeAttribute('style')
})

describe('resolveBranding', () => {
  it('falls back to defaults when no profile is published', () => {
    const branding = resolveBranding(buildSiteBundle())
    expect(branding.name).toBe('Atlas Docs')
    expect(branding.tagline).toBe('Atlas Site')
    expect(branding.logoSrc).toBe('')
    expect(branding.modes).toEqual(['light', 'dark', 'system'])
    expect(branding.defaultMode).toBe('system')
    expect(branding.customized).toBe(false)
    expect(branding.labels.on_this_page).toBe('On this page')
    expect(branding.searchEnabled).toBe(true)
  })

  it('brands the site from the published profile without theme.css', () => {
    const branding = resolveBranding(ihoBundle())
    expect(branding.profileName).toBe('iho')
    expect(branding.name).toBe('International Hydrographic Organization')
    expect(branding.tagline).toBe('Regulations for International (INT) Charts')
    expect(branding.publisher).toBe('IHO')
    expect(branding.logoSrc).toBe('/assets/profile/iho-logo.svg')
    expect(branding.logoAlt).toBe('IHO')
    expect(branding.palette).toEqual(IHO_PALETTE)
    expect(branding.fontBody).toBe('Source Serif 4')
    expect(branding.fontUrl).toBe(IHO_PROFILE.typography.font_url)
    expect(branding.modes).toEqual(['light', 'dark', 'sepia', 'oled', 'system'])
    expect(branding.defaultMode).toBe('light')
    expect(branding.labels.previous).toBe('Back')
    expect(branding.labels.next).toBe('Forward')
    expect(branding.labels.on_this_page).toBe('Clauses')
    expect(branding.searchPlaceholder).toBe('Search S-4…')
    expect(branding.searchMinimumQueryLength).toBe(2)
    expect(branding.customized).toBe(true)
  })

  it('reads the palette from theme token variables when only css_variables are published', () => {
    const branding = resolveBranding(
      buildSiteBundle({
        theme_tokens: {
          profile_name: 'iho',
          css_variables: {
            '--site-color-primary': '#05164D',
            '--site-color-accent': '#00AAA9',
            '--site-font-body': '"Source Serif 4", system-ui, sans-serif',
          },
        },
      }),
    )
    expect(branding.palette.primary).toBe('#05164D')
    expect(branding.palette.accent).toBe('#00AAA9')
    expect(branding.fontBody).toBe('"Source Serif 4", system-ui, sans-serif')
  })
})

describe('profile CSS variables', () => {
  it('exposes brand palette and fonts as custom properties', () => {
    const branding = resolveBranding(ihoBundle())
    const variables = brandVariables(branding)
    expect(variables['--site-brand-primary']).toBe('#05164D')
    expect(variables['--site-brand-accent']).toBe('#00AAA9')
    expect(variables['--site-brand-accent-deep']).toBe('#008887')
    expect(variables['--site-brand-gradient']).toContain('#05164D')
    expect(variables['--site-warm']).toBe('#FEDC5B')
    expect(variables['--site-font-body']).toContain('Source Serif 4')
    expect(variables['--site-font-mono']).toContain('Source Code Pro')
    expect(variables['--site-brand-primary-light']).toBe('#eaf5f5')
    expect(variables['--site-brand-accent-light']).toBe('#e0f7f6')
    expect(variables['--site-warm-light']).toBe('#fff9e6')
  })

  it('derives a dark navy top bar with white text for light mode', () => {
    const branding = resolveBranding(ihoBundle())
    const light = modeVariables(branding, 'light')
    expect(light['--site-topbar-bg']).toBe('#05164D')
    expect(light['--site-topbar-text']).toBe('#ffffff')
    expect(light['--site-sidebar-bg']).toBe('#eaf5f5')
    expect(light['--site-accent']).toContain('#008887')
    expect(light['--site-accent-soft']).toBe('#e0f7f6')
    expect(light['--site-mark-bg']).toBe('#fff9e6')
  })

  it('derives dark, OLED and sepia modes from the same palette', () => {
    const branding = resolveBranding(ihoBundle())
    const dark = modeVariables(branding, 'dark')
    expect(dark['--site-topbar-text']).toBe('#ffffff')
    expect(dark['--site-topbar-bg']).toContain('#05164D')
    expect(dark['--site-accent']).toContain('color-mix')
    expect(dark['--site-bg']).toContain('#05164D')
    expect(dark['--site-mark-bg']).toContain('#FEDC5B')

    const oled = modeVariables(branding, 'oled')
    expect(oled['--site-bg']).toBe('#000000')
    expect(oled['--site-topbar-bg']).toContain('#000000')

    const sepia = modeVariables(branding, 'sepia')
    expect(sepia['--site-bg']).toBe('#fff9e6')
    expect(sepia['--site-topbar-bg']).toContain('#05164D')
  })

  it('serializes variables to a CSS block and skips empty values', () => {
    const css = variablesToCss({ '--site-a': '#111', '--site-b': '' }, ':root')
    expect(css).toBe(':root {\n  --site-a: #111;\n}')
  })

  it('computes luminance to pick readable top bar text', () => {
    expect(luminance('#05164D')).toBeLessThan(0.35)
    expect(luminance('#FEDC5B')).toBeGreaterThan(0.35)
    expect(luminance('linear-gradient(red)')).toBeNull()
  })

  it('normalizes theme mode lists', () => {
    expect(normalizeModes([], undefined)).toEqual(['light', 'dark', 'system'])
    expect(normalizeModes(['dark', 'dark', 'oled'])).toEqual(['dark', 'oled', 'system'])
  })
})

describe('findNavigationEntry', () => {
  it('locates the navigation entry describing the current route', () => {
    const bundle = buildSiteBundle({
      navigation: [
        {
          id: 'main',
          entries: [
            {
              label: 'S-4',
              kind: 'publication',
              children: [
                {
                  label: 'Part A',
                  route: '/docs/overview.html',
                  kind: 'part',
                  status: 'in-force',
                  doctype: 'specification',
                  edition: '4.10.0',
                },
              ],
            },
          ],
        },
      ],
    })
    const entry = findNavigationEntry(bundle.navigation?.[0]?.entries, {
      path: '/docs/overview.html',
    })
    expect(entry?.doctype).toBe('specification')
    expect(entry?.status).toBe('in-force')
    expect(findNavigationEntry([], { path: '/nope.html' })).toBeNull()
  })
})

describe('navigation compaction', () => {
  it('hoists children of the non-routable edition tier and carries its edition value', () => {
    const entries = [
      {
        label: 'IHO S-4',
        route: '/s4-en.html',
        kind: 'publication',
        children: [
          {
            label: 'Regulations of the IHO for International (INT) Charts and Chart Specifications of the IHO',
            title: 'Regulations of the IHO for International (INT) Charts and Chart Specifications of the IHO',
            kind: 'edition',
            edition: '4.10.0',
            children: [
              {
                label: 'Part A',
                route: '/part-a.html',
                kind: 'part',
                children: [
                  { label: 'Section 100', route: '/s100.html', kind: 'section', children: [] },
                ],
              },
            ],
          },
        ],
      },
    ]
    const compact = compactNavigationEntries(entries)
    expect(compact).toHaveLength(1)
    const publication = compact[0]
    expect(publication.kind).toBe('publication')
    expect(publication.children).toHaveLength(1)
    expect(publication.children?.[0].kind).toBe('part')
    expect(publication.children?.[0].edition).toBe('4.10.0')
    expect(publication.children?.[0].children?.[0].route).toBe('/s100.html')
    // The original tree is not mutated.
    expect(entries[0].children?.[0].kind).toBe('edition')
  })

  it('keeps routable and non-repeating nodes intact', () => {
    const entries = [
      {
        label: 'Group',
        kind: 'part',
        children: [{ label: 'Overview', route: '/overview.html', kind: 'section', children: [] }],
      },
      {
        label: 'Other',
        route: '/other.html',
        kind: 'section',
        children: [{ label: 'Child', route: '/child.html', kind: 'section', children: [] }],
      },
    ]
    const compact = compactNavigationEntries(entries)
    expect(compact).toHaveLength(2)
    expect(compact[0].label).toBe('Group')
    expect(compact[1].kind).toBe('section')
  })
})

describe('in-document contents derivation', () => {
  it('uses content.headings when the chunk records them', () => {
    const root = document.createElement('div')
    root.innerHTML = '<div class="entry-content"><h2>Ignored</h2></div>'
    const headings = collectRouteHeadings(root, [
      {
        id: 'a',
        content: {
          html: '',
          headings: [
            { id: 'A-101', text: 'A-101 Purpose', level: 2 },
            { id: 'A-102', text: 'A-102 Principles', level: 3 },
          ],
        },
      },
    ])
    expect(headings.map((heading) => heading.id)).toEqual(['A-101', 'A-102'])
    expect(headings.map((heading) => heading.level)).toEqual([2, 3])
  })

  it('derives clause headings from Metanorma wrapper anchors, skipping the cover', () => {
    const root = document.createElement('div')
    root.innerHTML =
      '<article><div class="entry-content">' +
      '<div class="title-section"><h1>Cover title</h1></div>' +
      '<div class="main-section"><div id="_toc"><h1>Contents</h1></div>' +
      '<p class="doc-title">Section 100</p>' +
      '<div id="A-101"><h1><span class="caption-label">1</span><span class="caption-delim">  </span>A-101 Purpose</h1></div>' +
      '<div id="B-201"><h2>B-201 Specs</h2><div id="B-201-1"><h3>B-201.1 Detail</h3></div></div>' +
      '</div></div></article>'
    const headings = headingsFromDom(root)
    expect(headings).toEqual([
      { id: 'A-101', text: '1 A-101 Purpose', level: 2 },
      { id: 'B-201', text: 'B-201 Specs', level: 3 },
      { id: 'B-201-1', text: 'B-201.1 Detail', level: 4 },
    ])
  })

  it('ignores the document title h1 outside a main section and assigns ids', () => {
    const root = document.createElement('div')
    root.innerHTML =
      '<div class="entry-content"><h1>2 Details</h1><h2>Installation Steps</h2>' +
      '<h3>Installation Steps</h3></div>'
    const headings = headingsFromDom(root)
    expect(headings.map((heading) => heading.text)).toEqual(['Installation Steps', 'Installation Steps'])
    expect(root.querySelector('h2')?.id).toBe('installation-steps')
    expect(root.querySelector('h3')?.id).toBe('installation-steps-2')
  })

  it('returns an empty list for content without headings', () => {
    const root = document.createElement('div')
    root.innerHTML = '<div class="entry-content"><p>Only text.</p></div>'
    expect(headingsFromDom(root)).toEqual([])
    expect(collectRouteHeadings(null, [])).toEqual([])
  })
})
