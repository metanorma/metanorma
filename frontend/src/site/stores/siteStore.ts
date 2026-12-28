import { defineStore } from 'pinia'
import { computed, ref, shallowRef } from 'vue'
import type {
  BootConfig,
  BundleRoute,
  ChunkAlternate,
  ChunkEntry,
  CompatibilityDiagnostic,
  NavigationEntry,
  NavigationMeta,
  RouteChunk,
  SearchDocument,
  SiteBundle,
  SiteMetadata,
  VariantIndex,
  VariantValue,
} from '../types'
import { findNavigationEntry } from '../utils/profile'
import {
  checkCompatibility,
  dedupeDiagnostics,
  shellVersionDiagnostics,
  SUPPORTED_CONTRACT_VERSION,
  SUPPORTED_SCHEMA_VERSION,
} from '../utils/compat'
import {
  chunkUrl,
  joinSiteUrl,
  normalizeBasePath,
  normalizeHrefPath,
  normalizePath,
  parseVariantString,
  resolveRoute,
  routePathKey,
  selectNavigationTree,
  splitLocation,
} from '../utils/routing'

const DEFAULT_BOOT: BootConfig = {
  bundleUrl: 'site-bundle.json',
  basePath: '',
}

interface NavigateOptions {
  kind?: NavigationMeta['kind']
  force?: boolean
}

export const useSiteStore = defineStore('site', () => {
  const boot = ref<BootConfig>({ ...DEFAULT_BOOT })
  const bundle = shallowRef<SiteBundle | null>(null)
  const status = ref<'loading' | 'ready' | 'error'>('loading')
  const loadError = ref<string | null>(null)
  const diagnostics = ref<CompatibilityDiagnostic[]>([])

  const currentPath = ref('')
  const currentRoute = ref<BundleRoute | null>(null)
  const currentChunk = shallowRef<RouteChunk | null>(null)
  const chunkStatus = ref<'idle' | 'loading' | 'ready' | 'error'>('idle')
  const chunkError = ref<string | null>(null)
  const notFound = ref(false)

  const navSequence = ref(0)
  const navigationMeta = ref<NavigationMeta>({
    sequence: 0,
    kind: 'initial',
    hash: '',
    restoreScroll: null,
    focus: false,
    sameRoute: false,
  })

  const scrollPositions = new Map<string, number>()
  const chunkCache = new Map<string, RouteChunk>()
  const pendingChunks = new Map<string, Promise<RouteChunk>>()
  let loadToken = 0

  function configure(options: Partial<BootConfig>): void {
    boot.value = {
      ...boot.value,
      ...options,
      basePath: normalizeBasePath(options.basePath ?? boot.value.basePath),
    }
  }

  const routes = computed<BundleRoute[]>(() => bundle.value?.routes ?? [])
  const metadata = computed(() => bundle.value?.metadata ?? {})
  const siteName = computed(
    () => metadata.value.site_name || metadata.value.title || '',
  )
  const startRoute = computed(
    () => boot.value.startRoute || metadata.value.start_route || routes.value[0]?.path || '/',
  )
  const navigationTree = computed(() =>
    selectNavigationTree(bundle.value?.navigation, currentRoute.value?.variant),
  )
  const searchDocuments = computed<SearchDocument[]>(
    () => bundle.value?.search?.documents ?? [],
  )
  const currentNavigationEntry = computed<NavigationEntry | null>(() =>
    findNavigationEntry(navigationTree.value?.entries, currentRoute.value),
  )
  const variantAxes = computed<VariantIndex[]>(
    () => (bundle.value?.variants ?? []).filter((index) => (index.values?.length ?? 0) > 1),
  )
  const primaryEntry = computed(() => currentChunk.value?.entries?.[0] ?? null)
  const entries = computed(() => currentChunk.value?.entries ?? [])

  const routeIndex = computed(() => {
    const path = normalizeHrefPath(currentRoute.value?.path ?? '')
    return routes.value.findIndex((route) => normalizeHrefPath(route.path ?? '') === path)
  })
  const previousRoute = computed<BundleRoute | null>(() => {
    if (routeIndex.value <= 0) return null
    return routes.value[routeIndex.value - 1] ?? null
  })
  const nextRoute = computed<BundleRoute | null>(() => {
    if (routeIndex.value < 0 || routeIndex.value >= routes.value.length - 1) return null
    return routes.value[routeIndex.value + 1] ?? null
  })

  const pageTitle = computed(() => {
    const routeTitle = primaryEntry.value?.title || currentRoute.value?.title || ''
    const site = siteName.value || metadata.value.title || ''
    if (routeTitle && site && routeTitle !== site) return `${routeTitle} — ${site}`
    return routeTitle || site || 'Metanorma'
  })

  const currentVariantValues = computed<Record<string, string>>(() => {
    const route = currentRoute.value
    if (!route) return {}
    const values = parseVariantString(route.variant)
    if (route.edition && !values.edition) values.edition = route.edition
    if (route.locale && !values.locale) values.locale = route.locale
    return values
  })

  async function init(): Promise<void> {
    const token = ++loadToken
    status.value = 'loading'
    loadError.value = null
    diagnostics.value = []
    notFound.value = false
    currentRoute.value = null
    currentChunk.value = null
    chunkStatus.value = 'idle'
    chunkError.value = null
    chunkCache.clear()
    pendingChunks.clear()
    try {
      const response = await fetch(boot.value.bundleUrl, {
        headers: { Accept: 'application/json' },
      })
      if (!response.ok) {
        throw new Error(`Failed to load site bundle (${response.status})`)
      }
      const payload = (await response.json()) as SiteBundle
      if (token !== loadToken) return
      if (!payload || typeof payload !== 'object') {
        throw new Error('Invalid site bundle payload')
      }
      const findings = dedupeDiagnostics([
        ...checkCompatibility(
          payload,
          SUPPORTED_SCHEMA_VERSION,
          SUPPORTED_CONTRACT_VERSION,
        ),
        ...shellVersionDiagnostics({
          schemaVersion: boot.value.schemaVersion,
          contractVersion: boot.value.contractVersion,
        }),
      ])
      if (findings.length > 0) {
        diagnostics.value = findings
        loadError.value = 'The site bundle is not compatible with this runtime.'
        status.value = 'error'
        return
      }
      bundle.value = payload
      status.value = 'ready'
      const target = typeof window !== 'undefined'
        ? `${window.location.pathname}${window.location.search}${window.location.hash}`
        : (payload.metadata?.start_route ?? '/')
      await navigate(target, { kind: 'initial' })
    } catch (error) {
      if (token !== loadToken) return
      status.value = 'error'
      loadError.value = error instanceof Error ? error.message : String(error)
    }
  }

  async function reload(): Promise<void> {
    await init()
  }

  function rememberScroll(y?: number): void {
    if (typeof window === 'undefined') return
    const value = y ?? window.scrollY ?? 0
    const key = routePathKey(window.location.pathname, window.location.search, window.location.hash)
    scrollPositions.set(key, Math.max(0, value))
  }

  function applyHistory(
    canonicalTarget: string,
    kind: NavigationMeta['kind'],
    canonicalized: boolean,
  ): void {
    if (typeof window === 'undefined' || !window.history) return
    const current = `${window.location.pathname}${window.location.search}${window.location.hash}`
    if (canonicalTarget === current) return
    if (kind === 'push') {
      window.history.pushState({ metanorma: true }, '', canonicalTarget)
      return
    }
    if (canonicalized || kind === 'replace' || kind === 'pop' || kind === 'initial') {
      window.history.replaceState({ metanorma: true }, '', canonicalTarget)
    }
  }

  async function navigate(target: string, options: NavigateOptions = {}): Promise<void> {
    if (!bundle.value) return
    const kind = options.kind ?? 'push'
    const base = typeof window !== 'undefined' ? window.location.href : 'http://site.invalid/'
    const parts = splitLocation(target, base)
    if (kind === 'push' && typeof window !== 'undefined') rememberScroll()

    const resolution = resolveRoute({
      pathname: parts.pathname,
      routes: routes.value,
      redirects: bundle.value.redirects ?? [],
      startRoute: startRoute.value,
      basePath: boot.value.basePath,
    })

    const canonicalPathname = resolution.notFound
      ? normalizeHrefPath(parts.pathname)
      : resolution.canonicalPath
    const canonicalTarget = `${canonicalPathname}${parts.search}${parts.hash}`
    applyHistory(canonicalTarget, kind, resolution.redirected || resolution.notFound)

    const sequence = ++navSequence.value
    const targetKey = routePathKey(canonicalPathname, parts.search, parts.hash)
    const restoreScroll = kind === 'pop' ? (scrollPositions.get(targetKey) ?? null) : null
    const sameRoute = Boolean(
      resolution.route &&
      currentRoute.value &&
      normalizeHrefPath(currentRoute.value.path) === normalizeHrefPath(resolution.route.path) &&
      chunkStatus.value === 'ready' &&
      !notFound.value &&
      !options.force,
    )

    navigationMeta.value = {
      sequence,
      kind,
      hash: parts.hash,
      restoreScroll,
      focus: kind !== 'initial' && !parts.hash,
      sameRoute,
    }
    currentPath.value = `${canonicalPathname}${parts.search}`

    if (sameRoute) {
      notFound.value = false
      return
    }

    if (resolution.notFound || !resolution.route) {
      notFound.value = true
      currentRoute.value = null
      currentChunk.value = null
      chunkStatus.value = 'ready'
      chunkError.value = null
      applyNotFoundHead()
      return
    }

    const route = resolution.route
    notFound.value = false
    currentRoute.value = route
    const dataChunk = route.data_chunk ?? ''
    if (!dataChunk) {
      const emptyChunk: RouteChunk = {
        route: { path: route.path, title: route.title, kind: route.kind },
        entries: [],
      }
      currentChunk.value = emptyChunk
      chunkStatus.value = 'ready'
      chunkError.value = null
      applyRouteHead(route, emptyChunk)
      return
    }

    const cached = chunkCache.get(dataChunk)
    if (cached) {
      currentChunk.value = cached
      chunkStatus.value = 'ready'
      chunkError.value = null
      applyRouteHead(route, cached)
      return
    }

    currentChunk.value = null
    chunkStatus.value = 'loading'
    chunkError.value = null
    try {
      const chunk = await loadChunk(route)
      if (sequence !== navSequence.value) return
      currentChunk.value = chunk
      chunkStatus.value = 'ready'
      applyRouteHead(route, chunk)
    } catch (error) {
      if (sequence !== navSequence.value) return
      chunkError.value = error instanceof Error ? error.message : String(error)
      chunkStatus.value = 'error'
    }
  }

  function loadChunk(route: BundleRoute): Promise<RouteChunk> {
    const dataChunk = route.data_chunk ?? ''
    const cached = chunkCache.get(dataChunk)
    if (cached) return Promise.resolve(cached)
    const pending = pendingChunks.get(dataChunk)
    if (pending) return pending
    const base = typeof window !== 'undefined' ? window.location.href : 'http://site.invalid/'
    const url = chunkUrl(dataChunk, boot.value.bundleUrl, base)
    const promise = fetch(url, { headers: { Accept: 'application/json' } })
      .then(async (response) => {
        if (!response.ok) {
          throw new Error(`Failed to load route data (${response.status})`)
        }
        const chunk = (await response.json()) as RouteChunk
        if (!chunk || typeof chunk !== 'object') {
          throw new Error('Invalid route data chunk')
        }
        chunkCache.set(dataChunk, chunk)
        return chunk
      })
      .finally(() => {
        pendingChunks.delete(dataChunk)
      })
    pendingChunks.set(dataChunk, promise)
    return promise
  }

  async function retryRoute(): Promise<void> {
    const route = currentRoute.value
    if (!route) return
    if (route.data_chunk) {
      chunkCache.delete(route.data_chunk)
      pendingChunks.delete(route.data_chunk)
    }
    await navigate(route.path, { kind: 'replace', force: true })
  }

  async function handlePopState(): Promise<void> {
    if (typeof window === 'undefined') return
    await navigate(
      `${window.location.pathname}${window.location.search}${window.location.hash}`,
      { kind: 'pop' },
    )
  }

  async function navigateVariant(_index: VariantIndex, value: VariantValue): Promise<void> {
    if (!value.route) return
    if (
      currentRoute.value &&
      normalizeHrefPath(currentRoute.value.path) === normalizeHrefPath(value.route)
    ) {
      return
    }
    await navigate(value.route, { kind: 'push' })
  }

  function variantValue(name: string): string | undefined {
    return currentVariantValues.value[name]
  }

  function setMetaDescription(value: string | undefined): void {
    if (typeof document === 'undefined' || !document.head) return
    let meta = document.head.querySelector('meta[name="description"]')
    if (!value) {
      if (meta) meta.remove()
      return
    }
    if (!meta) {
      meta = document.createElement('meta')
      meta.setAttribute('name', 'description')
      document.head.appendChild(meta)
    }
    meta.setAttribute('content', value)
  }

  function setCanonical(href: string | undefined): void {
    if (typeof document === 'undefined' || !document.head) return
    let link = document.head.querySelector('link[rel="canonical"]')
    if (!href) {
      if (link) link.remove()
      return
    }
    if (!link) {
      link = document.createElement('link')
      link.setAttribute('rel', 'canonical')
      document.head.appendChild(link)
    }
    link.setAttribute('href', href)
  }

  function setAlternates(alternates: ChunkAlternate[] | undefined): void {
    if (typeof document === 'undefined' || !document.head) return
    for (const existing of Array.from(
      document.head.querySelectorAll('link[rel="alternate"][data-metanorma-alt]'),
    )) {
      existing.remove()
    }
    for (const alternate of alternates ?? []) {
      const href = alternate.href || alternate.path
      if (!href) continue
      const link = document.createElement('link')
      link.setAttribute('rel', 'alternate')
      link.setAttribute('data-metanorma-alt', 'true')
      if (alternate.hreflang) link.setAttribute('hreflang', alternate.hreflang)
      link.setAttribute('href', href)
      document.head.appendChild(link)
    }
  }

  function setMetaTag(attribute: 'name' | 'property', key: string, value: string | undefined): void {
    if (typeof document === 'undefined' || !document.head) return
    const selector = `meta[${attribute}="${key}"]`
    let meta = document.head.querySelector(selector) as HTMLMetaElement | null
    if (!value) {
      meta?.remove()
      return
    }
    if (!meta) {
      meta = document.createElement('meta')
      meta.setAttribute(attribute, key)
      meta.setAttribute('data-metanorma-meta', 'true')
      document.head.appendChild(meta)
    }
    meta.setAttribute('content', value)
  }

  function setJsonLd(id: string, data: Record<string, unknown> | null): void {
    if (typeof document === 'undefined' || !document.head) return
    const selector = `script[data-metanorma-jsonld="${id}"]`
    const existing = document.head.querySelector(selector)
    if (!data) {
      existing?.remove()
      return
    }
    const script = (existing as HTMLScriptElement | null) ?? document.createElement('script')
    script.setAttribute('type', 'application/ld+json')
    script.setAttribute('data-metanorma-jsonld', id)
    script.textContent = JSON.stringify(data).replace(/</g, '\\u003c')
    if (!existing) document.head.appendChild(script)
  }

  function profileImageHref(meta: SiteMetadata, image: string | undefined): string | undefined {
    const text = String(image ?? '').trim()
    if (!text) return undefined
    if (/^https?:\/\//i.test(text)) return text
    const tokens = bundle.value?.theme_tokens
    const logo = tokens?.logo ? String(tokens.logo) : ''
    const base = text.split('/').pop() ?? ''
    const resolved = logo && base && logo.split('/').pop() === base ? logo : text
    return joinSiteUrl(meta.base_url, resolved.startsWith('/') ? resolved : `/${resolved}`)
  }

  function applySocialMeta(
    route: BundleRoute,
    primary: ChunkEntry | null,
    meta: SiteMetadata,
    title: string,
    canonical: string | undefined,
    language: string | undefined,
  ): void {
    if (typeof document === 'undefined' || !document.head) return
    const profile = bundle.value?.site_profile
    const social = profile?.metadata?.social
    const description = primary?.description || meta.description
    const siteName = meta.site_name || meta.title || ''
    setMetaTag('property', 'og:type', social?.open_graph_type || 'website')
    setMetaTag('property', 'og:title', title || siteName)
    setMetaTag('property', 'og:site_name', siteName || undefined)
    setMetaTag('property', 'og:description', description)
    setMetaTag('property', 'og:url', canonical)
    const image = profileImageHref(meta, social?.image)
    setMetaTag('property', 'og:image', image)
    setMetaTag('property', 'og:image:alt', image ? social?.image_alt : undefined)
    setMetaTag('name', 'twitter:card', social?.twitter_card || 'summary')
    setMetaTag('name', 'twitter:title', title || siteName)
    setMetaTag('name', 'twitter:description', description)
    setMetaTag('name', 'twitter:image', image)
    const keywords = Array.isArray(meta.keywords) && meta.keywords.length > 0
      ? meta.keywords.join(', ')
      : undefined
    setMetaTag('name', 'keywords', keywords)

    const context = 'https://schema.org'
    setJsonLd('website', {
      '@context': context,
      '@type': 'WebSite',
      name: siteName || title,
      url: meta.base_url || canonical || route.path,
      description: meta.description,
      inLanguage: meta.language || language,
      keywords: meta.keywords ?? [],
    })
    setJsonLd('webpage', {
      '@context': context,
      '@type': 'WebPage',
      name: title,
      url: canonical || route.path,
      description: description,
      inLanguage: language || meta.language,
      keywords: meta.keywords ?? [],
    })
  }

  function applyRouteHead(route: BundleRoute, chunk: RouteChunk | null): void {
    if (typeof document === 'undefined') return
    const meta = metadata.value
    const primary = chunk?.entries?.[0] ?? null
    const title = primary?.title || route.title || meta.title || ''
    const site = meta.site_name || meta.title || ''
    document.title = title && site && title !== site ? `${title} — ${site}` : (title || site || 'Metanorma')
    const language = route.locale || meta.language
    if (language) document.documentElement.setAttribute('lang', language)
    if (meta.direction) document.documentElement.setAttribute('dir', meta.direction)
    setMetaDescription(primary?.description || meta.description)
    const canonical = chunk?.route?.canonical_url ||
      joinSiteUrl(meta.base_url, route.path, boot.value.basePath || undefined)
    setCanonical(canonical)
    setAlternates(chunk?.route?.alternates)
    applySocialMeta(route, primary, meta, title, canonical, language)
  }

  function applyNotFoundHead(): void {
    if (typeof document === 'undefined') return
    const site = siteName.value || metadata.value.title || ''
    document.title = site ? `Page not found — ${site}` : 'Page not found'
    setMetaDescription(metadata.value.description)
    setCanonical(undefined)
    setAlternates([])
    const meta = metadata.value
    const title = document.title
    applySocialMeta(
      { path: currentPath.value || '/404.html', title },
      null,
      meta,
      title,
      undefined,
      meta.language,
    )
  }

  return {
    boot,
    bundle,
    status,
    loadError,
    diagnostics,
    currentPath,
    currentRoute,
    currentChunk,
    chunkStatus,
    chunkError,
    notFound,
    navSequence,
    navigationMeta,
    routes,
    metadata,
    siteName,
    startRoute,
    navigationTree,
    currentNavigationEntry,
    searchDocuments,
    variantAxes,
    primaryEntry,
    entries,
    routeIndex,
    previousRoute,
    nextRoute,
    pageTitle,
    currentVariantValues,
    configure,
    init,
    reload,
    navigate,
    retryRoute,
    handlePopState,
    navigateVariant,
    variantValue,
    rememberScroll,
    normalizePath,
  }
})
