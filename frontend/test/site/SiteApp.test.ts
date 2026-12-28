import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { nextTick } from 'vue'
import { flushPromises, mount, type VueWrapper } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import SiteApp from '@/site/SiteApp.vue'
import { useSiteStore } from '@/site/stores/siteStore'
import { useThemeStore } from '@/site/stores/themeStore'
import { buildSiteBundle, makeFetchMock } from './fixtures'

let wrapper: VueWrapper | null = null

async function settle(): Promise<void> {
  for (let i = 0; i < 6; i++) {
    await flushPromises()
    await nextTick()
  }
}

function resetDom(): void {
  window.history.replaceState({}, '', '/docs/overview.html')
  localStorage.clear()
  document.head.innerHTML = ''
  document.body.innerHTML = ''
  document.body.className = ''
  document.title = ''
  document.documentElement.removeAttribute('data-theme')
  document.documentElement.removeAttribute('data-theme-mode')
  document.documentElement.removeAttribute('data-theme-profile')
  document.documentElement.removeAttribute('data-theme-modes')
  document.documentElement.removeAttribute('data-reader-width')
  document.documentElement.removeAttribute('data-reader-focus')
  document.documentElement.style.removeProperty('--reader-font-scale')
  document.documentElement.removeAttribute('style')
  document.documentElement.removeAttribute('data-site-profile')
  document.documentElement.removeAttribute('data-reduced-motion')
  document.documentElement.removeAttribute('lang')
  document.documentElement.removeAttribute('dir')
  Object.defineProperty(window, 'scrollY', { value: 0, configurable: true })
}

async function mountApp(options: {
  bundle?: ReturnType<typeof buildSiteBundle>
  path?: string
  overrides?: Record<string, () => Promise<{ ok: boolean; status: number; json: () => Promise<unknown> }>>
} = {}) {
  const pinia = createPinia()
  setActivePinia(pinia)
  if (options.path) window.history.replaceState({}, '', options.path)
  vi.stubGlobal(
    'fetch',
    vi.fn(makeFetchMock(options.bundle ?? buildSiteBundle(), undefined, options.overrides)),
  )
  const site = useSiteStore(pinia)
  site.configure({
    bundleUrl: '/docs/site-bundle.json',
    basePath: '/docs',
    startRoute: '/docs/overview.html',
    contractVersion: '1.0',
    schemaVersion: '1.0',
  })
  wrapper = mount(SiteApp, {
    global: { plugins: [pinia] },
    attachTo: document.body,
  })
  await settle()
  return { wrapper, site, pinia }
}

function clickElement(element: Element): void {
  element.dispatchEvent(
    new MouseEvent('click', { bubbles: true, cancelable: true, button: 0 }),
  )
}

describe('SiteApp runtime', () => {
  beforeEach(() => {
    resetDom()
  })

  afterEach(() => {
    wrapper?.unmount()
    wrapper = null
    vi.unstubAllGlobals()
    document.body.innerHTML = ''
    document.body.className = ''
    document.head.innerHTML = ''
    localStorage.clear()
    document.documentElement.removeAttribute('data-theme')
    document.documentElement.removeAttribute('data-theme-mode')
    document.documentElement.removeAttribute('data-theme-profile')
    document.documentElement.removeAttribute('style')
    document.documentElement.removeAttribute('data-site-profile')
    document.documentElement.removeAttribute('data-reduced-motion')
  })

  it('renders the persistent shell, navigation and rendered entry content', async () => {
    const { wrapper: app } = await mountApp()

    expect(app.find('.site-topbar').exists()).toBe(true)
    expect(app.find('.site-brand').text()).toContain('Atlas Docs')
    expect(app.find('.site-brand').attributes('href')).toBe('/docs/overview.html')

    const nav = app.find('#site-sidebar')
    expect(nav.exists()).toBe(true)
    expect(nav.attributes('aria-label')).toBe('Site navigation')
    expect(nav.text()).toContain('Atlas Guide')
    const current = nav.find('a[aria-current="page"]')
    expect(current.exists()).toBe(true)
    expect(current.text()).toContain('Overview')

    expect(app.find('.breadcrumbs').text()).toContain('Atlas Guide')
    expect(app.find('.entry-content').text()).toContain('Welcome to the atlas.')
    expect(app.find('.entry-content strong').text()).toBe('atlas')
    expect(app.find('.entry-content h2#scope').exists()).toBe(true)
    expect(app.find('.entry-links a').attributes('href')).toBe('/docs/details.html')
    expect(app.find('.prev-next a[rel="next"]').attributes('href')).toBe('/docs/details.html')
    expect(app.find('.on-this-page').text()).toContain('1.1 Scope')
    expect(app.find('select[data-variant-axis="locale"]').exists()).toBe(true)
    expect(app.find('select[data-variant-axis="edition"]').exists()).toBe(false)

    expect(document.title).toBe('Overview — Atlas Docs')
    const announcer = document.getElementById('route-announcer')
    expect(announcer?.textContent).toBe('Overview — Atlas Docs loaded')
    expect(document.documentElement.getAttribute('data-theme-profile')).toBe('default-docs')

    const canonical = document.head.querySelector('link[rel="canonical"]')
    expect(canonical?.getAttribute('href')).toBe('https://example.org/docs/overview.html')
  })

  it('navigates client-side on link click with focus management and announcements', async () => {
    const { wrapper: app } = await mountApp()
    const main = app.find('#main-content').element as HTMLElement
    const link = app.find('a[data-nav-route="/docs/details.html"]')
    expect(link.exists()).toBe(true)

    clickElement(link.element)
    await settle()

    expect(window.location.pathname).toBe('/docs/details.html')
    expect(app.find('.entry-content').text()).toContain('Details body.')
    expect(app.find('.breadcrumbs').text()).toContain('Details')
    expect(document.title).toBe('Details — Atlas Docs')
    expect(document.activeElement).toBe(main)
    expect(document.getElementById('route-announcer')?.textContent)
      .toBe('Details — Atlas Docs loaded')
    expect(app.find('.prev-next a[rel="prev"]').attributes('href')).toBe('/docs/overview.html')
    expect(app.find('a[data-nav-route="/docs/details.html"]').attributes('aria-current')).toBe('page')
  })

  it('intercepts internal links inside rendered entry content', async () => {
    const { wrapper: app } = await mountApp()
    const contentLink = app.find('.entry-content a[href="/docs/details.html#assembly"]')
    expect(contentLink.exists()).toBe(true)

    clickElement(contentLink.element)
    await settle()

    expect(window.location.pathname).toBe('/docs/details.html')
    expect(window.location.hash).toBe('#assembly')
    expect(app.find('.entry-content h2#assembly').exists()).toBe(true)
  })

  it('renders not-found state for unknown routes', async () => {
    const { site } = await mountApp({ path: '/docs/missing.html' })
    await settle()

    expect(site.notFound).toBe(true)
    expect(document.body.textContent).toContain('Page not found')
    expect(document.body.textContent).toContain('/docs/missing.html')
    expect(document.title).toBe('Page not found — Atlas Docs')
    expect(document.getElementById('route-announcer')?.textContent)
      .toBe('Page not found: /docs/missing.html')
  })

  it('opens search with keyboard shortcut, searches and navigates to a result', async () => {
    const { wrapper: app } = await mountApp()
    const trigger = app.find('[data-search-trigger]').element as HTMLElement
    trigger.focus()
    document.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'k', ctrlKey: true, bubbles: true }),
    )
    await settle()

    expect(app.find('[role="dialog"]').exists()).toBe(true)
    const input = app.find('[data-search-input]')
    expect(document.activeElement).toBe(input.element)
    expect(app.text()).toContain('Browse 3 pages')

    await input.setValue('details')
    await settle()
    expect(app.find('[role="option"]').text()).toContain('Details')

    await input.trigger('keydown', { key: 'Enter' })
    await settle()

    expect(app.find('[role="dialog"]').exists()).toBe(false)
    expect(window.location.pathname).toBe('/docs/details.html')
    expect(app.find('.entry-content').text()).toContain('Details body.')
  })

  it('closes search on Escape and restores focus to the trigger', async () => {
    const { wrapper: app } = await mountApp()
    const trigger = app.find('[data-search-trigger]').element as HTMLElement
    trigger.focus()
    await app.find('[data-search-trigger]').trigger('click')
    await settle()
    expect(app.find('[role="dialog"]').exists()).toBe(true)

    const input = app.find('[data-search-input]')
    await input.trigger('keydown', { key: 'Escape' })
    await settle()
    expect(app.find('[role="dialog"]').exists()).toBe(false)
    expect(document.activeElement).toBe(trigger)
  })

  it('switches light, dark and system themes and persists the choice', async () => {
    const { wrapper: app } = await mountApp()
    await app.find('[data-theme-trigger]').trigger('click')
    await settle()
    expect(app.find('[role="menu"]').exists()).toBe(true)

    await app.find('[data-theme-option="dark"]').trigger('click')
    await settle()
    expect(document.documentElement.dataset.theme).toBe('dark')
    expect(document.documentElement.dataset.themeMode).toBe('dark')
    expect(localStorage.getItem('metanorma-site-theme')).toBe('dark')
    expect(app.find('[role="menu"]').exists()).toBe(false)

    await app.find('[data-theme-trigger]').trigger('click')
    await settle()
    await app.find('[data-theme-option="system"]').trigger('click')
    await settle()
    expect(document.documentElement.dataset.themeMode).toBe('system')
    expect(localStorage.getItem('metanorma-site-theme')).toBe('system')
    expect(['light', 'dark']).toContain(document.documentElement.dataset.theme)
  })

  it('offers the profile theme modes and persists sepia/OLED choices', async () => {
    const { wrapper: app } = await mountApp({
      bundle: buildSiteBundle({
        theme: { kind: 'theme', name: 'pdfa', version: '1' },
        theme_tokens: {
          theme_name: 'pdfa',
          profile_name: 'pdfa',
          default_mode: 'light',
          modes: ['light', 'sepia', 'dark', 'oled'],
        },
        site_profile: {
          id: 'pdfa',
          theme: { modes: ['light', 'sepia', 'dark', 'oled'], default_mode: 'light' },
        },
      }),
    })
    expect(document.documentElement.dataset.themeProfile).toBe('pdfa')
    expect(document.documentElement.dataset.themeMode).toBe('light')

    await app.find('[data-theme-trigger]').trigger('click')
    await settle()
    expect(app.find('[data-theme-option="sepia"]').exists()).toBe(true)
    expect(app.find('[data-theme-option="oled"]').exists()).toBe(true)

    await app.find('[data-theme-option="sepia"]').trigger('click')
    await settle()
    expect(document.documentElement.dataset.theme).toBe('sepia')
    expect(document.documentElement.dataset.themeMode).toBe('sepia')
    expect(localStorage.getItem('metanorma-site-theme')).toBe('sepia')

    await app.find('[data-theme-trigger]').trigger('click')
    await settle()
    await app.find('[data-theme-option="oled"]').trigger('click')
    await settle()
    expect(document.documentElement.dataset.theme).toBe('oled')
    expect(document.documentElement.style.colorScheme).toBe('dark')
  })

  it('offers copy-link, print and reader settings actions', async () => {
    const writeText = vi.fn().mockResolvedValue(undefined)
    Object.defineProperty(navigator, 'clipboard', {
      configurable: true,
      value: { writeText },
    })
    const printSpy = vi.fn()
    vi.stubGlobal('print', printSpy)
    const { wrapper: app } = await mountApp()

    await app.find('[data-copy-link]').trigger('click')
    await settle()
    expect(writeText).toHaveBeenCalledWith(window.location.href)
    expect(app.find('[data-copy-link]').text()).toContain('Link copied')

    await app.find('[data-print-page]').trigger('click')
    expect(printSpy).toHaveBeenCalled()

    await app.find('[data-reader-trigger]').trigger('click')
    await settle()
    await app.find('[data-reader-font-increase]').trigger('click')
    await app.find('[data-reader-width-wide]').trigger('click')
    await app.find('[data-reader-focus-toggle]').setValue(true)
    expect(document.documentElement.style.getPropertyValue('--reader-font-scale')).toBe('1.1')
    expect(document.documentElement.dataset.readerWidth).toBe('wide')
    expect(document.documentElement.dataset.readerFocus).toBe('true')
    expect(JSON.parse(localStorage.getItem('metanorma-reader-settings') || '{}'))
      .toMatchObject({ fontScale: 1.1, width: 'wide', focus: true })

    await app.find('[data-reader-reset]').trigger('click')
    expect(document.documentElement.style.getPropertyValue('--reader-font-scale')).toBe('1')
    expect(document.documentElement.dataset.readerWidth).toBe('standard')
    expect(document.documentElement.dataset.readerFocus).toBe('false')
  })

  it('switches variant routes from the header selector', async () => {
    const { wrapper: app } = await mountApp()
    const select = app.find('select[data-variant-axis="locale"]')
    await select.setValue('fr')
    await settle()

    expect(window.location.pathname).toBe('/docs/fr/overview.html')
    expect(app.find('.entry-content').text()).toContain('Contenu français.')
    expect(document.title).toBe('Aperçu — Atlas Docs')
    expect(app.find('#site-sidebar').text()).toContain('Aperçu')
    expect(app.find('#site-sidebar').text()).not.toContain('Overview')
  })

  it('derives on-this-page entries for content headings without ids', async () => {
    const overrides = {
      'data/details.json': async () => ({
        ok: true,
        status: 200,
        json: async () => ({
          route: {
            path: '/docs/details.html',
            title: 'Details',
            canonical_url: 'https://example.org/docs/details.html',
          },
          entries: [
            {
              id: 'details',
              title: 'Details',
              content: {
                html: '<h1>2 Details</h1><h2>Installation Steps</h2><p>Body.</p><h3>Installation Steps</h3>',
              },
            },
          ],
        }),
      }),
    }
    const { wrapper: app } = await mountApp({ overrides })
    clickElement(app.find('a[data-nav-route="/docs/details.html"]').element)
    await settle()

    const heading = app.find('.entry-content h2')
    expect(heading.attributes('id')).toBe('installation-steps')
    const second = app.find('.entry-content h3')
    expect(second.attributes('id')).toBe('installation-steps-2')
    const links = app.findAll('.on-this-page .otp-link')
    expect(links.map((link) => link.text())).toEqual(['Installation Steps', 'Installation Steps'])
    expect(links[0]?.attributes('href')).toBe('#installation-steps')
  })

  it('offers a collapsible in-document TOC for narrow layouts', async () => {
    const { wrapper: app } = await mountApp()

    const inline = app.find('.on-this-page-inline')
    expect(inline.exists()).toBe(true)
    expect(inline.element.tagName).toBe('DETAILS')
    expect(inline.find('.otp-inline-summary').text()).toContain('On this page')
    expect(inline.find('.otp-inline-count').text()).toBe('2')
    expect(inline.findAll('.otp-link').map((link) => link.text()))
      .toEqual(['1.1 Scope', '1.1.1 More'])

    const details = inline.element as HTMLDetailsElement
    details.open = true
    await inline.find('.otp-link').trigger('click')
    await settle()

    expect(details.open).toBe(false)
    expect(window.location.hash).toBe('#scope')
    expect(app.find('.on-this-page .otp-link').attributes('href')).toBe('#scope')
  })

  it('uses profile labels to separate collection and document navigation', async () => {
    const bundle = buildSiteBundle({
      site_profile: {
        labels: {
          documents: 'Documents',
          on_this_page: 'Contents of this page',
        },
      },
    })
    const { wrapper: app } = await mountApp({ bundle })

    expect(app.find('#site-sidebar .sidebar-eyebrow').text()).toBe('Documents')
    expect(app.find('#site-sidebar .sidebar-filter-input').attributes('placeholder'))
      .toBe('Filter documents…')
    expect(app.find('.on-this-page').attributes('aria-label'))
      .toBe('Contents of this page')
    expect(app.find('.on-this-page-inline .otp-inline-summary').text())
      .toContain('Contents of this page')
  })

  it('shows structured diagnostics for incompatible bundles', async () => {
    const { site } = await mountApp({
      bundle: buildSiteBundle({ contract_version: '2.0' }),
    })
    await settle()

    expect(site.status).toBe('error')
    expect(document.body.textContent).toContain('The site bundle is not compatible with this runtime.')
    expect(document.body.textContent).toContain('contract_version_incompatible')
    expect(document.body.textContent).toContain('Expected 1.0, received 2.0')
  })

  it('retries loading a route chunk from the error state', async () => {
    let attempts = 0
    const overrides = {
      'data/details.json': async () => {
        attempts += 1
        if (attempts === 1) {
          return { ok: false, status: 500, json: async () => ({}) }
        }
        return {
          ok: true,
          status: 200,
          json: async () => ({
            route: {
              path: '/docs/details.html',
              title: 'Details',
              canonical_url: 'https://example.org/docs/details.html',
            },
            entries: [
              {
                id: 'details',
                title: 'Details',
                content: { html: '<h1>Details</h1><p>Recovered content.</p>' },
              },
            ],
          }),
        }
      },
    }
    const { wrapper: app } = await mountApp({ overrides })
    const link = app.find('a[data-nav-route="/docs/details.html"]')
    clickElement(link.element)
    await settle()

    expect(document.body.textContent).toContain('Unable to load this page')
    const retry = app.findAll('button').find((button) => button.text().includes('Try again'))
    expect(retry).toBeDefined()
    await retry?.trigger('click')
    await settle()

    expect(app.find('.entry-content').text()).toContain('Recovered content.')
    expect(document.title).toBe('Details — Atlas Docs')
  })

  it('renders rich contents metadata, groups and filtering', async () => {
    const bundle = buildSiteBundle({
      navigation: [
        {
          id: 'main',
          title: 'Atlas Site',
          entries: [
            {
              label: 'Atlas Guide',
              title: 'Atlas Guide',
              kind: 'part',
              children: [
                {
                  label: 'Overview',
                  title: 'Overview',
                  route: '/docs/overview.html',
                  kind: 'document',
                  doctype: 'application-note',
                  identifier: 'PDFa AN 001:2018 (1.0.0)',
                  status: 'published',
                  edition: '1',
                  date: '2018-09-17',
                  children: [],
                },
                {
                  label: 'Details',
                  title: 'Details',
                  route: '/docs/details.html',
                  kind: 'document',
                  doctype: 'best-practice-guide',
                  identifier: 'PDFa BPG 001:2023 (1.1.0)',
                  status: 'published',
                  edition: '1.1',
                  date: '2023-07-06',
                  children: [],
                },
              ],
            },
          ],
        },
      ],
    })
    const { wrapper: app } = await mountApp({ bundle })
    const nav = app.find('#site-sidebar')

    expect(nav.text()).toContain('Contents')
    expect(nav.find('.sidebar-count').text()).toBe('2 pages')
    expect(nav.find('.nav-group-label').exists()).toBe(true)
    expect(nav.text()).toContain('Application Notes')
    expect(nav.text()).toContain('Best Practice Guides')
    expect(nav.text()).toContain('AN')
    expect(nav.text()).toContain('AN 001:2018')
    expect(nav.text()).toContain('v1.0.0')
    expect(nav.text()).toContain('Published')
    expect(nav.find('.nav-badge-num').exists()).toBe(false)

    const filter = nav.find('input[data-nav-filter]')
    await filter.setValue('bpg')
    await settle()
    expect(nav.text()).toContain('Details')
    expect(nav.text()).toContain('1/2')
    expect(nav.find('a[data-nav-route="/docs/overview.html"]').exists()).toBe(false)

    await filter.setValue('no-such-document')
    await settle()
    expect(nav.text()).toContain('No contents match')

    await filter.setValue('')
    await settle()
    expect(nav.find('a[data-nav-route="/docs/overview.html"]').exists()).toBe(true)
    expect(nav.find('a[data-nav-route="/docs/details.html"]').exists()).toBe(true)
  })

  it('brands the shell from a published site profile', async () => {
    const bundle = buildSiteBundle({
      site_profile: {
        id: 'iho',
        title: 'IHO S-4',
        tagline: 'Regulations for International (INT) Charts',
        brand: {
          name: 'International Hydrographic Organization',
          publisher: 'IHO',
          url: 'https://iho.int',
          logo: { file: 'iho-logo.svg', alt: 'IHO logo' },
        },
        palette: {
          primary: '#05164D',
          accent: '#00AAA9',
          accent_deep: '#008887',
          primary_light: '#eaf5f5',
          accent_light: '#e0f7f6',
          warm: '#FEDC5B',
          warm_light: '#fff9e6',
          gradient: 'linear-gradient(135deg, #03103a 0%, #05164D 50%, #00AAA9 100%)',
        },
        typography: { font_body: 'Source Serif 4', font_sans: 'Source Sans 3', font_mono: 'Source Code Pro' },
        labels: { previous: 'Back', next: 'Forward', on_this_page: 'Clauses' },
        theme: { modes: ['light', 'dark'], default_mode: 'light' },
      },
      assets: [
        { path: 'assets/app.iife.js', kind: 'script', media_type: 'text/javascript' },
        { path: 'assets/profile/iho-logo.svg', kind: 'image', media_type: 'image/svg+xml' },
      ],
    })
    const { wrapper: app } = await mountApp({ bundle })

    expect(app.find('.site-brand').text()).toContain('International Hydrographic Organization')
    expect(app.find('.site-brand-subtitle').text()).toBe('Regulations for International (INT) Charts')
    const logo = app.find('img[data-brand-logo]')
    expect(logo.exists()).toBe(true)
    expect(logo.attributes('src')).toBe('/assets/profile/iho-logo.svg')
    expect(logo.attributes('alt')).toBe('IHO logo')

    // Profile palette is applied as inline CSS custom properties.
    const root = document.documentElement
    expect(root.style.getPropertyValue('--site-brand-primary')).toBe('#05164D')
    expect(root.style.getPropertyValue('--site-topbar-bg')).toBe('#05164D')
    expect(root.style.getPropertyValue('--site-accent-soft')).toBe('#e0f7f6')
    expect(root.style.getPropertyValue('--site-sidebar-bg')).toBe('#eaf5f5')
    expect(root.style.getPropertyValue('--site-font-body')).toContain('Source Serif 4')
    expect(root.dataset.siteProfile).toBe('iho')
    expect(root.dataset.themeMode).toBe('light')
    // The injected style element carries light and dark mode blocks.
    const style = document.head.querySelector('style[data-metanorma-profile="site-profile"]')
    expect(style?.textContent).toContain(':root[data-theme="dark"]')
    expect(style?.textContent).toContain('--site-brand-accent: #00AAA9')

    // Labels drive navigation and in-document contents.
    expect(app.find('.on-this-page .otp-title').text()).toBe('Clauses')
    expect(app.find('.prev-next a[rel="next"]').text()).toContain('Forward')

    // Switching to dark re-derives the top bar variables from the palette.
    useThemeStore().setMode('dark')
    await settle()
    expect(root.style.getPropertyValue('--site-topbar-bg')).toContain('#05164D')
    expect(root.style.getPropertyValue('--site-topbar-text')).toBe('#ffffff')
  })

  it('navigates previous and next routes with bracket shortcuts', async () => {
    const { wrapper: app } = await mountApp()
    document.dispatchEvent(new KeyboardEvent('keydown', { key: ']', bubbles: true }))
    await settle()
    expect(window.location.pathname).toBe('/docs/details.html')
    expect(app.find('.entry-content').text()).toContain('Details body.')

    document.dispatchEvent(new KeyboardEvent('keydown', { key: '[', bubbles: true }))
    await settle()
    expect(window.location.pathname).toBe('/docs/overview.html')
  })

  it('derives the contents rail from Metanorma clause markup', async () => {
    const overrides = {
      'data/details.json': async () => ({
        ok: true,
        status: 200,
        json: async () => ({
          route: { path: '/docs/details.html', title: 'Details' },
          entries: [
            {
              id: 'details',
              title: 'Details',
              content: {
                html:
                  '<div class="title-section"><h1>Cover</h1></div>' +
                  '<div class="main-section"><div id="toc"><h1>Contents</h1></div>' +
                  '<div id="A-101"><h1><span class="caption-label">1</span>A-101 Purpose</h1></div>' +
                  '<div id="A-102"><h2>A-102 Principles</h2></div></div>',
              },
            },
          ],
        }),
      }),
    }
    const { wrapper: app } = await mountApp({ overrides })
    clickElement(app.find('a[data-nav-route="/docs/details.html"]').element)
    await settle()

    const links = app.findAll('.on-this-page .otp-link')
    expect(links.map((link) => link.attributes('href'))).toEqual(['#A-101', '#A-102'])
    expect(links[0]?.text()).toContain('A-101 Purpose')
  })
})
