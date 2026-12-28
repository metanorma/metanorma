import { describe, it, expect } from 'vitest'
import {
  assetRootFromBundleUrl,
  chunkUrl,
  findRouteByPath,
  isBaseRoot,
  isExternalHref,
  isFileAssetHref,
  joinSiteUrl,
  normalizeBasePath,
  normalizeHrefPath,
  normalizePath,
  parseVariantString,
  resolveRoute,
  selectNavigationTree,
  splitLocation,
} from '@/site/utils/routing'
import type { BundleRedirect, BundleRoute, NavigationTree } from '@/site/types'

const routes: BundleRoute[] = [
  {
    path: '/docs/clause/one.html',
    title: 'One',
    aliases: ['/docs/old-one.html'],
    data_chunk: 'data/one.json',
  },
  {
    path: '/docs/clause/two.html',
    title: 'Two',
    data_chunk: 'data/two.json',
  },
]

const redirects: BundleRedirect[] = [
  { from: '/docs/legacy.html', to: '/docs/clause/one.html', status: 301 },
  { from: '/docs/chain.html', to: '/docs/legacy.html', status: 302 },
]

describe('path normalization', () => {
  it('normalizes slashes and preserves the root', () => {
    expect(normalizePath('/')).toBe('/')
    expect(normalizePath('')).toBe('/')
    expect(normalizePath('/docs/')).toBe('/docs')
    expect(normalizePath('docs//a/')).toBe('/docs/a')
    expect(normalizeHrefPath('/docs/clause/one.html/')).toBe('/docs/clause/one.html')
  })

  it('normalizes the deployment base path', () => {
    expect(normalizeBasePath(undefined)).toBe('')
    expect(normalizeBasePath('/')).toBe('')
    expect(normalizeBasePath('docs/')).toBe('/docs')
    expect(normalizeBasePath('/docs/')).toBe('/docs')
  })

  it('detects the base root', () => {
    expect(isBaseRoot('/', '')).toBe(true)
    expect(isBaseRoot('/docs/', '/docs')).toBe(true)
    expect(isBaseRoot('/docs', '/docs')).toBe(true)
    expect(isBaseRoot('/docs/clause', '/docs')).toBe(false)
  })

  it('treats the shell file opened by name as the base root', () => {
    expect(isBaseRoot('/index.html', '')).toBe(true)
    expect(isBaseRoot('/docs/index.html', '/docs')).toBe(true)
    expect(isBaseRoot('/docs/clause/index.html', '/docs')).toBe(false)
  })

  it('splits absolute and relative locations', () => {
    expect(splitLocation('/docs/a.html?x=1#part', 'http://example.test/base/')).toEqual({
      pathname: '/docs/a.html',
      search: '?x=1',
      hash: '#part',
    })
    expect(splitLocation('a.html#part', 'http://example.test/docs/one.html')).toEqual({
      pathname: '/docs/a.html',
      search: '',
      hash: '#part',
    })
  })
})

describe('route resolution', () => {
  it('finds routes by path and alias', () => {
    expect(findRouteByPath(routes, '/docs/clause/one.html')?.title).toBe('One')
    expect(findRouteByPath(routes, '/docs/old-one.html')?.title).toBe('One')
    expect(findRouteByPath(routes, '/missing')).toBeNull()
  })

  it('resolves a direct route', () => {
    const result = resolveRoute({
      pathname: '/docs/clause/two.html',
      routes,
      redirects,
      startRoute: '/docs/clause/one.html',
      basePath: '/docs',
    })
    expect(result.route?.title).toBe('Two')
    expect(result.canonicalPath).toBe('/docs/clause/two.html')
    expect(result.redirected).toBe(false)
    expect(result.notFound).toBe(false)
  })

  it('follows redirect chains and canonicalizes aliases', () => {
    const redirect = resolveRoute({
      pathname: '/docs/chain.html',
      routes,
      redirects,
      basePath: '/docs',
    })
    expect(redirect.route?.title).toBe('One')
    expect(redirect.canonicalPath).toBe('/docs/clause/one.html')
    expect(redirect.redirected).toBe(true)

    const alias = resolveRoute({
      pathname: '/docs/old-one.html',
      routes,
      redirects,
      basePath: '/docs',
    })
    expect(alias.route?.title).toBe('One')
    expect(alias.canonicalPath).toBe('/docs/clause/one.html')
    expect(alias.redirected).toBe(true)
  })

  it('maps the site root to the start route', () => {
    const root = resolveRoute({
      pathname: '/docs/',
      routes,
      redirects,
      startRoute: '/docs/clause/one.html',
      basePath: '/docs',
    })
    expect(root.route?.title).toBe('One')
    expect(root.canonicalPath).toBe('/docs/clause/one.html')
    expect(root.redirected).toBe(true)
  })

  it('reports missing routes as not found', () => {
    const missing = resolveRoute({
      pathname: '/docs/nope.html',
      routes,
      redirects,
      basePath: '/docs',
    })
    expect(missing.route).toBeNull()
    expect(missing.notFound).toBe(true)
  })

  it('stops on redirect loops', () => {
    const looped = resolveRoute({
      pathname: '/a.html',
      routes: [],
      redirects: [
        { from: '/a.html', to: '/b.html' },
        { from: '/b.html', to: '/a.html' },
      ],
    })
    expect(looped.notFound).toBe(true)
  })
})

describe('asset and chunk URLs', () => {
  it('resolves data chunks relative to the bundle URL', () => {
    expect(
      chunkUrl('data/one.json', '/docs/site-bundle.json', 'http://example.test/docs/x.html'),
    ).toBe('http://example.test/docs/data/one.json')
    expect(
      chunkUrl('data/one.json', 'site-bundle.json', 'http://example.test/docs/x.html'),
    ).toBe('http://example.test/docs/data/one.json')
    expect(assetRootFromBundleUrl('/docs/site-bundle.json')).toBe('/docs/')
    expect(assetRootFromBundleUrl('site-bundle.json')).toBe('')
  })

  it('joins canonical site URLs', () => {
    expect(joinSiteUrl('https://example.test/docs', '/docs/a.html', '/docs')).toBe(
      'https://example.test/docs/a.html',
    )
    expect(joinSiteUrl('https://example.test', '/a.html')).toBe('https://example.test/a.html')
    expect(joinSiteUrl(undefined, '/a.html')).toBe('/a.html')
  })

  it('classifies external and asset hrefs', () => {
    expect(isExternalHref('https://example.test/a')).toBe(true)
    expect(isExternalHref('mailto:a@example.test')).toBe(true)
    expect(isExternalHref('//example.test/a')).toBe(true)
    expect(isExternalHref('/docs/a.html')).toBe(false)
    expect(isFileAssetHref('/docs/files/a.pdf')).toBe(true)
    expect(isFileAssetHref('/docs/clause/one.html')).toBe(false)
    expect(isFileAssetHref('/docs/clause/one')).toBe(false)
    expect(isFileAssetHref('/docs/clause/one/')).toBe(false)
  })
})

describe('variants and navigation trees', () => {
  it('parses variant scope strings', () => {
    expect(parseVariantString('edition=1,locale=en')).toEqual({ edition: '1', locale: 'en' })
    expect(parseVariantString('')).toEqual({})
    expect(parseVariantString(undefined)).toEqual({})
  })

  it('prefers the matching variant navigation tree', () => {
    const trees: NavigationTree[] = [
      { id: 'main', entries: [{ label: 'All' }] },
      { id: 'fr', variant: 'locale=fr', entries: [{ label: 'Fr' }] },
      { id: 'en', variant: 'locale=en', entries: [{ label: 'En' }] },
    ]
    expect(selectNavigationTree(trees, 'locale=fr')?.id).toBe('fr')
    expect(selectNavigationTree(trees, 'locale=de')?.id).toBe('main')
    expect(selectNavigationTree(trees, undefined)?.id).toBe('main')
    expect(selectNavigationTree([], 'locale=fr')).toBeNull()
    expect(selectNavigationTree([trees[1]], undefined)?.id).toBe('fr')
  })
})
