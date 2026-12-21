import { beforeEach, afterEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { useSiteStore } from '@/site/stores/siteStore'
import { buildSiteBundle, detailsChunk, makeFetchMock, overviewChunk } from './fixtures'

function resetDom(): void {
  window.history.replaceState({}, '', '/docs/overview.html')
  localStorage.clear()
  document.head.innerHTML = ''
  document.title = ''
  document.documentElement.removeAttribute('lang')
  document.documentElement.removeAttribute('dir')
}

describe('useSiteStore', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    resetDom()
  })

  afterEach(() => {
    vi.unstubAllGlobals()
  })

  function configureStore(bundleUrl = '/docs/site-bundle.json') {
    const store = useSiteStore()
    store.configure({
      bundleUrl,
      basePath: '/docs',
      startRoute: '/docs/overview.html',
      contractVersion: '1.0',
      schemaVersion: '1.0',
    })
    return store
  }

  it('loads the bundle, resolves the initial route and fetches its chunk', async () => {
    vi.stubGlobal('fetch', vi.fn(makeFetchMock()))
    const store = configureStore()
    await store.init()

    expect(store.status).toBe('ready')
    expect(store.diagnostics).toEqual([])
    expect(store.bundle?.metadata?.site_name).toBe('Atlas Docs')
    expect(store.currentRoute?.path).toBe('/docs/overview.html')
    expect(store.chunkStatus).toBe('ready')
    expect(store.entries.map((entry) => entry.id)).toEqual(['overview'])
    expect(store.primaryEntry?.title).toBe('Overview')
    expect(store.pageTitle).toBe('Overview — Atlas Docs')
    expect(document.title).toBe('Overview — Atlas Docs')
    expect(document.documentElement.getAttribute('lang')).toBe('en')

    const canonical = document.head.querySelector('link[rel="canonical"]')
    expect(canonical?.getAttribute('href')).toBe('https://example.org/docs/overview.html')

    expect(store.previousRoute).toBeNull()
    expect(store.nextRoute?.title).toBe('Details')
    expect(store.navigationTree?.id).toBe('main')
    expect(store.variantAxes.map((axis) => axis.name)).toEqual(['locale'])
    expect(store.variantValue('locale')).toBe('en')
    expect(store.navigationMeta.kind).toBe('initial')
  })

  it('applies route-specific social metadata and JSON-LD', async () => {
    const bundle = buildSiteBundle({
      site_profile: {
        id: 'pdfa',
        metadata: {
          social: {
            image: 'assets/pdfa-logo.svg',
            image_alt: 'PDF Association logo',
            open_graph_type: 'website',
            twitter_card: 'summary',
          },
        },
      },
      theme_tokens: { logo: 'assets/profile/assets/pdfa-logo.svg' },
    })
    vi.stubGlobal('fetch', vi.fn(makeFetchMock(bundle)))
    const store = configureStore()
    await store.init()

    expect(document.head.querySelector('meta[property="og:title"]')?.getAttribute('content'))
      .toBe('Overview')
    expect(document.head.querySelector('meta[property="og:url"]')?.getAttribute('content'))
      .toBe('https://example.org/docs/overview.html')
    expect(document.head.querySelector('meta[property="og:image"]')?.getAttribute('content'))
      .toBe('https://example.org/docs/assets/profile/assets/pdfa-logo.svg')
    expect(document.head.querySelector('meta[name="twitter:card"]')?.getAttribute('content'))
      .toBe('summary')
    const page = document.head.querySelector('script[data-metanorma-jsonld="webpage"]')
    expect(page?.textContent).toContain('"@type":"WebPage"')
    expect(page?.textContent).toContain('"name":"Overview"')
  })

  it('redirects aliases and configured redirects to canonical routes', async () => {
    vi.stubGlobal('fetch', vi.fn(makeFetchMock()))
    window.history.replaceState({}, '', '/docs/old-overview.html')
    const store = configureStore()
    await store.init()

    expect(store.currentRoute?.path).toBe('/docs/overview.html')
    expect(window.location.pathname).toBe('/docs/overview.html')
    expect(store.navigationMeta.sequence).toBeGreaterThan(0)

    window.history.replaceState({}, '', '/docs/legacy.html')
    await store.handlePopState()
    expect(store.currentRoute?.path).toBe('/docs/overview.html')
    expect(window.location.pathname).toBe('/docs/overview.html')
  })

  it('navigates between routes and caches chunks', async () => {
    const fetchMock = vi.fn(makeFetchMock())
    vi.stubGlobal('fetch', fetchMock)
    const store = configureStore()
    await store.init()
    const initialCalls = fetchMock.mock.calls.length

    await store.navigate('/docs/details.html', { kind: 'push' })
    expect(store.currentRoute?.path).toBe('/docs/details.html')
    expect(store.entries[0]?.title).toBe('Details')
    expect(window.location.pathname).toBe('/docs/details.html')
    expect(document.title).toBe('Details — Atlas Docs')
    expect(store.navigationMeta.focus).toBe(true)
    expect(store.previousRoute?.title).toBe('Overview')
    expect(fetchMock.mock.calls.length).toBe(initialCalls + 1)

    await store.navigate('/docs/overview.html', { kind: 'push' })
    expect(store.currentRoute?.path).toBe('/docs/overview.html')
    expect(fetchMock.mock.calls.length).toBe(initialCalls + 1)
  })

  it('resolves the site root to the start route', async () => {
    vi.stubGlobal('fetch', vi.fn(makeFetchMock()))
    window.history.replaceState({}, '', '/docs/')
    const store = configureStore()
    await store.init()
    expect(store.currentRoute?.path).toBe('/docs/overview.html')
    expect(window.location.pathname).toBe('/docs/overview.html')
  })

  it('reports unknown routes as not found', async () => {
    vi.stubGlobal('fetch', vi.fn(makeFetchMock()))
    window.history.replaceState({}, '', '/docs/missing.html')
    const store = configureStore()
    await store.init()

    expect(store.notFound).toBe(true)
    expect(store.currentRoute).toBeNull()
    expect(store.chunkStatus).toBe('ready')
    expect(document.title).toBe('Page not found — Atlas Docs')
    expect(document.head.querySelector('link[rel="canonical"]')).toBeNull()
  })

  it('reports structured diagnostics for incompatible bundles', async () => {
    vi.stubGlobal('fetch', vi.fn(makeFetchMock(buildSiteBundle({ contract_version: '2.0' }))))
    const store = configureStore()
    await store.init()

    expect(store.status).toBe('error')
    expect(store.currentRoute).toBeNull()
    expect(store.diagnostics.map((d) => d.code)).toContain('contract_version_incompatible')
    const diagnostic = store.diagnostics.find((d) => d.code === 'contract_version_incompatible')
    expect(diagnostic?.field).toBe('contract_version')
    expect(diagnostic?.expected).toBe('1.0')
    expect(diagnostic?.actual).toBe('2.0')
  })

  it('retries failed route chunks', async () => {
    let attempts = 0
    const overrides = {
      'data/details.json': async () => {
        attempts += 1
        if (attempts === 1) {
          return {
            ok: false,
            status: 500,
            json: async () => ({}),
          }
        }
        return {
          ok: true,
          status: 200,
          json: async () => JSON.parse(JSON.stringify(detailsChunk)),
        }
      },
    }
    vi.stubGlobal('fetch', vi.fn(makeFetchMock(buildSiteBundle(), {
      'data/overview.json': overviewChunk,
    }, overrides)))
    const store = configureStore()
    await store.init()

    await store.navigate('/docs/details.html', { kind: 'push' })
    expect(store.chunkStatus).toBe('error')
    expect(store.chunkError).toContain('500')

    await store.retryRoute()
    expect(store.chunkStatus).toBe('ready')
    expect(store.entries[0]?.title).toBe('Details')
    expect(attempts).toBe(2)
  })

  it('selects variant-specific navigation and switches variants', async () => {
    vi.stubGlobal('fetch', vi.fn(makeFetchMock()))
    const store = configureStore()
    await store.init()
    expect(store.navigationTree?.id).toBe('main')

    await store.navigate('/docs/fr/overview.html', { kind: 'push' })
    expect(store.currentVariantValues.locale).toBe('fr')
    expect(store.navigationTree?.id).toBe('main-fr')
    expect(store.variantValue('locale')).toBe('fr')

    const frIndex = store.variantAxes.find((axis) => axis.name === 'locale')
    const enValue = frIndex?.values?.find((value) => value.value === 'en')
    if (!frIndex || !enValue) throw new Error('expected locale values')
    await store.navigateVariant(frIndex, enValue)
    expect(store.currentRoute?.path).toBe('/docs/overview.html')
  })

  it('remembers scroll positions for popstate restoration', async () => {
    vi.stubGlobal('fetch', vi.fn(makeFetchMock()))
    const store = configureStore()
    await store.init()
    Object.defineProperty(window, 'scrollY', { value: 140, configurable: true })
    store.rememberScroll(140)

    await store.navigate('/docs/details.html', { kind: 'push' })
    window.history.replaceState({}, '', '/docs/overview.html')
    await store.handlePopState()

    expect(store.currentRoute?.path).toBe('/docs/overview.html')
    expect(store.navigationMeta.restoreScroll).toBe(140)
    expect(store.navigationMeta.kind).toBe('pop')
    Object.defineProperty(window, 'scrollY', { value: 0, configurable: true })
  })
})
