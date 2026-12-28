// Client-side routing helpers for the static SiteBundle.
//
// Route paths in a SiteBundle already include the deployment base path
// (for example `/docs/clause/one.html`). The runtime matches the browser
// pathname against the route table, route aliases and configured redirects.

import type { BundleRedirect, BundleRoute, NavigationTree } from '../types'

export interface ResolvedLocation {
  pathname: string
  search: string
  hash: string
}

export interface RouteResolution {
  route: BundleRoute | null
  canonicalPath: string
  redirected: boolean
  notFound: boolean
}

export function normalizePath(path: string): string {
  let value = String(path ?? '').trim()
  if (value === '') return '/'
  if (!value.startsWith('/')) value = `/${value}`
  value = value.replace(/\/{2,}/g, '/')
  if (value.length > 1 && value.endsWith('/')) {
    value = value.replace(/\/+$/, '')
  }
  return value.length === 0 ? '/' : value
}

export function normalizeHrefPath(path: string): string {
  let value = normalizePath(decodePath(path))
  if (value === '') value = '/'
  return value
}

export function decodePath(path: string): string {
  try {
    return decodeURIComponent(path)
  } catch {
    return path
  }
}

export function normalizeBasePath(basePath: string | undefined | null): string {
  const raw = String(basePath ?? '').trim()
  if (!raw || raw === '/') return ''
  const prefixed = raw.startsWith('/') ? raw : `/${raw}`
  return prefixed.replace(/\/+$/, '')
}

export function splitLocation(target: string, base: string): ResolvedLocation {
  try {
    const url = new URL(target, base)
    return { pathname: url.pathname, search: url.search, hash: url.hash }
  } catch {
    const [beforeHash, ...hashParts] = String(target).split('#')
    const hash = hashParts.length ? `#${hashParts.join('#')}` : ''
    const [pathname, ...queryParts] = beforeHash.split('?')
    const search = queryParts.length ? `?${queryParts.join('?')}` : ''
    return { pathname: pathname || '/', search, hash }
  }
}

export function isBaseRoot(pathname: string, basePath: string | undefined): boolean {
  // `/index.html` is the directory index of the base: a host that serves the
  // shell file by name resolves it to the site root and its start route
  const normalized = normalizeHrefPath(normalizeHrefPath(pathname).replace(/\/index\.html?$/i, ''))
  const base = normalizeBasePath(basePath)
  return normalized === (base === '' ? '/' : base)
}

export function buildRouteLookup(routes: BundleRoute[]): {
  byPath: Map<string, BundleRoute>
  byAlias: Map<string, BundleRoute>
} {
  const byPath = new Map<string, BundleRoute>()
  const byAlias = new Map<string, BundleRoute>()
  for (const route of routes) {
    if (!route?.path) continue
    const key = normalizeHrefPath(route.path)
    if (!byPath.has(key)) byPath.set(key, route)
    for (const alias of route.aliases ?? []) {
      if (!alias) continue
      const aliasKey = normalizeHrefPath(alias)
      if (!byAlias.has(aliasKey)) byAlias.set(aliasKey, route)
    }
  }
  return { byPath, byAlias }
}

export function buildRedirectLookup(redirects: BundleRedirect[]): Map<string, string> {
  const map = new Map<string, string>()
  for (const redirect of redirects) {
    if (!redirect?.from || !redirect.to) continue
    const key = normalizeHrefPath(redirect.from)
    if (!map.has(key)) map.set(key, redirect.to)
  }
  return map
}

export function findRouteByPath(routes: BundleRoute[], pathname: string): BundleRoute | null {
  const { byPath, byAlias } = buildRouteLookup(routes)
  const key = normalizeHrefPath(pathname)
  return byPath.get(key) ?? byAlias.get(key) ?? null
}

export function resolveRoute(input: {
  pathname: string
  routes: BundleRoute[]
  redirects?: BundleRedirect[]
  startRoute?: string
  basePath?: string
}): RouteResolution {
  const routes = input.routes ?? []
  const { byPath, byAlias } = buildRouteLookup(routes)
  const redirects = buildRedirectLookup(input.redirects ?? [])

  let key = normalizeHrefPath(input.pathname)
  let redirected = false
  const seen = new Set<string>()
  let guard = 0
  while (redirects.has(key) && guard < 20) {
    if (seen.has(key)) break
    seen.add(key)
    const next = redirects.get(key) as string
    const nextKey = normalizeHrefPath(splitLocation(next, 'http://site.invalid').pathname)
    if (nextKey === key) break
    key = nextKey
    redirected = true
    guard += 1
  }

  let route = byPath.get(key) ?? null
  if (!route) {
    const alias = byAlias.get(key)
    if (alias) {
      route = alias
      redirected = true
    }
  }

  if (!route && isBaseRoot(input.pathname, input.basePath) && input.startRoute) {
    const startKey = normalizeHrefPath(input.startRoute)
    const startRoute = byPath.get(startKey) ?? byAlias.get(startKey) ?? null
    if (startRoute) {
      route = startRoute
      redirected = normalizeHrefPath(startRoute.path) !== normalizeHrefPath(input.pathname)
    }
  }

  if (!route) {
    return {
      route: null,
      canonicalPath: key,
      redirected,
      notFound: true,
    }
  }

  const canonicalPath = route.path
  if (normalizeHrefPath(canonicalPath) !== key) redirected = true
  return {
    route,
    canonicalPath,
    redirected,
    notFound: false,
  }
}

export function chunkUrl(
  dataChunk: string,
  bundleUrl: string,
  base: string,
): string {
  try {
    const bundleAbsolute = new URL(bundleUrl, base)
    return new URL(dataChunk, bundleAbsolute).toString()
  } catch {
    if (!dataChunk) return dataChunk
    if (dataChunk.startsWith('/')) return dataChunk
    return `/data/${dataChunk.replace(/^\.?\//, '')}`
  }
}

export function assetRootFromBundleUrl(bundleUrl: string): string {
  const withoutQuery = String(bundleUrl ?? '').split(/[?#]/)[0]
  const index = withoutQuery.lastIndexOf('/')
  return index === -1 ? '' : withoutQuery.slice(0, index + 1)
}

export function parseVariantString(variant: string | undefined | null): Record<string, string> {
  const values: Record<string, string> = {}
  if (!variant) return values
  for (const part of String(variant).split(',')) {
    const trimmed = part.trim()
    if (!trimmed) continue
    const index = trimmed.indexOf('=')
    if (index === -1) continue
    const key = trimmed.slice(0, index).trim()
    const value = trimmed.slice(index + 1).trim()
    if (key) values[key] = value
  }
  return values
}

export function selectNavigationTree(
  trees: NavigationTree[] | undefined | null,
  variant: string | undefined,
): NavigationTree | null {
  const list = trees ?? []
  if (list.length === 0) return null
  const routeVariant = variant ?? ''
  if (routeVariant !== '') {
    const match = list.find((tree) => (tree.variant ?? '') === routeVariant)
    if (match) return match
  }
  const ungrouped = list.find((tree) => !tree.variant)
  return ungrouped ?? list[0] ?? null
}

export function isExternalHref(href: string): boolean {
  return /^(?:[a-z][a-z0-9+.-]*:|\/\/)/i.test(href)
}

export function isFileAssetHref(pathname: string): boolean {
  const lastSegment = pathname.split('/').pop() ?? ''
  if (!lastSegment) return false
  if (lastSegment.endsWith('/')) return false
  const dot = lastSegment.lastIndexOf('.')
  if (dot <= 0) return false
  const extension = lastSegment.slice(dot + 1).toLowerCase()
  return !['html', 'htm'].includes(extension)
}

export function routePathKey(pathname: string, search: string, hash: string): string {
  return `${normalizeHrefPath(pathname)}${search}${hash}`
}

export function joinSiteUrl(
  baseUrl: string | undefined,
  path: string,
  basePath?: string,
): string {
  const base = String(baseUrl ?? '').replace(/\/+$/, '')
  if (!base) return path
  let value = path
  if (basePath) {
    const baseUriPath = base.replace(/^[a-z][a-z0-9+.-]*:\/\/[^/]*/i, '')
    if (baseUriPath === basePath || baseUriPath.endsWith(basePath)) {
      if (value === basePath || value.startsWith(`${basePath}/`)) {
        value = value.slice(basePath.length) || '/'
      }
    }
  }
  return `${base}${value.startsWith('/') ? value : `/${value}`}`
}

export function locationFromUrl(target: string, base: string): string {
  const parts = splitLocation(target, base)
  return `${parts.pathname}${parts.search}${parts.hash}`
}
