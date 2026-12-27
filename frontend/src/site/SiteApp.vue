<template>
  <div class="site-shell" :class="{ 'sidebar-open': ui.sidebarOpen }">
    <div v-if="showProgress" class="reading-progress" aria-hidden="true">
      <div class="reading-progress-bar" :style="{ width: `${progress}%` }"></div>
    </div>

    <SiteHeader />

    <div
      class="site-body"
      :class="{ 'no-sidebar': !hasSidebar, 'has-toc': ui.headings.length > 0 }"
    >
      <SiteSidebar v-if="hasSidebar" />
      <div
        v-if="ui.sidebarOpen && hasSidebar"
        class="sidebar-backdrop"
        aria-hidden="true"
        @click="ui.closeSidebar()"
      ></div>

      <div class="site-main-column">
        <main
          id="main-content"
          ref="mainRef"
          class="site-main"
          tabindex="-1"
          :aria-busy="busy ? 'true' : undefined"
        >
          <template v-if="site.status === 'error'">
            <ErrorState
              title="Unable to load site"
              :message="site.loadError || 'The site bundle could not be loaded.'"
              :diagnostics="site.diagnostics"
              retry-label="Reload site"
              @retry="retryBundle"
            />
          </template>

          <LoadingState v-else-if="site.status === 'loading'" label="Loading site…" />

          <NotFoundState
            v-else-if="site.notFound"
            :path="site.currentPath"
          />

          <LoadingState
            v-else-if="site.chunkStatus === 'loading' || site.chunkStatus === 'idle'"
          />

          <ErrorState
            v-else-if="site.chunkStatus === 'error'"
            title="Unable to load this page"
            :message="site.chunkError || 'The route data chunk could not be loaded.'"
            @retry="retryRoute"
          />

          <EmptyState v-else-if="site.entries.length === 0" :route="site.currentRoute" />

          <template v-else>
            <Breadcrumbs
              :items="site.primaryEntry?.breadcrumb ?? []"
              :current-path="site.currentRoute?.path ?? ''"
            />
            <OnThisPage variant="inline" />
            <EntryActions />
            <div class="entry-list">
              <EntryArticle
                v-for="(entry, index) in site.entries"
                :key="entry.id"
                :entry="entry"
                :heading-tag="index === 0 ? 'h1' : 'h2'"
              />
            </div>
            <PrevNext :previous="site.previousRoute" :next="site.nextRoute" />
          </template>
        </main>
        <SiteFooter />
      </div>

      <OnThisPage />
    </div>

    <SearchOverlay v-if="ui.searchOpen" />
  </div>
</template>

<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import type { NavigationMeta } from './types'
import {
  isExternalHref,
  isFileAssetHref,
  resolveRoute,
} from './utils/routing'
import { collectRouteHeadings } from './utils/headings'
import { useSiteStore } from './stores/siteStore'
import { useSiteUiStore } from './stores/uiStore'
import { useThemeStore } from './stores/themeStore'
import SiteHeader from './components/SiteHeader.vue'
import SiteSidebar from './components/SiteSidebar.vue'
import Breadcrumbs from './components/Breadcrumbs.vue'
import EntryArticle from './components/EntryArticle.vue'
import EntryActions from './components/EntryActions.vue'
import PrevNext from './components/PrevNext.vue'
import OnThisPage from './components/OnThisPage.vue'
import SiteFooter from './components/SiteFooter.vue'
import SearchOverlay from './components/SearchOverlay.vue'
import LoadingState from './components/LoadingState.vue'
import ErrorState from './components/ErrorState.vue'
import NotFoundState from './components/NotFoundState.vue'
import EmptyState from './components/EmptyState.vue'

const props = withDefaults(
  defineProps<{
    initialize?: boolean
  }>(),
  { initialize: true },
)

const site = useSiteStore()
const ui = useSiteUiStore()
const theme = useThemeStore()

const mainRef = ref<HTMLElement | null>(null)
const progress = ref(0)
const showProgress = ref(false)
let scrollRaf = 0
let handledSequence = -1

const busy = computed(
  () => site.status === 'loading' || site.chunkStatus === 'loading',
)
const hasSidebar = computed(
  () => (site.navigationTree?.entries?.length ?? 0) > 0,
)

watch(
  () => site.bundle,
  (bundle) => {
    const themeRef = bundle?.theme ?? null
    const tokens = bundle?.theme_tokens
    const profile = bundle?.site_profile
    const ref = themeRef ?? (tokens?.theme_name || tokens?.profile_name
      ? { kind: 'theme', name: tokens.theme_name || tokens.profile_name }
      : null)
    theme.setProfile(ref)
    // The published site profile brands the site (logo, palette, fonts,
    // modes) with no frontend change; defaults apply when it is absent.
    theme.setBundle(bundle)
    const modes = tokens?.modes?.length ? tokens.modes : profile?.theme?.modes
    const defaultMode = tokens?.default_mode || profile?.theme?.default_mode
    theme.configure({ modes, defaultMode })
  },
  { immediate: true },
)

watch(
  () => theme.branding,
  () => {
    void nextTick(() => applyShellLabels())
  },
)

watch(
  () => site.currentRoute?.path ?? site.currentPath,
  () => {
    ui.closeSidebar()
  },
)

watch(
  () => [
    site.status,
    site.notFound,
    site.chunkStatus,
    site.chunkError,
    site.navigationMeta.sequence,
    site.currentPath,
  ],
  () => {
    void handleNavigationComplete()
  },
  { immediate: true },
)

async function handleNavigationComplete(): Promise<void> {
  const meta = site.navigationMeta
  if (!meta) return
  const ready = site.status === 'error' ||
    (site.status === 'ready' &&
      (site.notFound || site.chunkStatus === 'ready' || site.chunkStatus === 'error'))
  if (!ready) return
  if (meta.sequence === handledSequence) return
  handledSequence = meta.sequence
  await nextTick()
  collectHeadings()
  applyNavigationScroll(meta)
  announceNavigation(meta)
  if (typeof window !== 'undefined' && typeof CustomEvent !== 'undefined') {
    document.dispatchEvent(new CustomEvent('metanorma:content', {
      detail: { root: mainRef.value, path: site.currentPath },
    }))
  }
}

function collectHeadings(): void {
  if (
    site.status !== 'ready' ||
    site.notFound ||
    site.chunkStatus !== 'ready' ||
    !mainRef.value
  ) {
    ui.setHeadings([])
    return
  }
  // Prefer the headings recorded in the route chunk; otherwise derive them
  // from the rendered content so the rail is never empty for clause leaves.
  ui.setHeadings(collectRouteHeadings(mainRef.value, site.entries))
}

function prefersReducedMotion(): boolean {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') {
    return false
  }
  try {
    return window.matchMedia('(prefers-reduced-motion: reduce)').matches
  } catch {
    return false
  }
}

function withoutSmoothScroll(action: () => void): void {
  if (typeof document === 'undefined') {
    action()
    return
  }
  const root = document.documentElement
  const previous = root.style.scrollBehavior
  root.style.scrollBehavior = 'auto'
  action()
  root.style.scrollBehavior = previous
}

function scrollToHash(hash: string, smooth = false): boolean {
  if (!hash) return false
  const raw = hash.startsWith('#') ? hash.slice(1) : hash
  let id = raw
  try {
    id = decodeURIComponent(raw)
  } catch {
    id = raw
  }
  if (!id) return false
  const element = document.getElementById(id)
  if (!element) return false
  if (typeof element.scrollIntoView === 'function') {
    const behavior = smooth && !prefersReducedMotion() ? 'smooth' : 'auto'
    if (behavior === 'smooth') {
      element.scrollIntoView({ behavior, block: 'start' })
    } else {
      withoutSmoothScroll(() => {
        element.scrollIntoView({ behavior: 'auto', block: 'start' })
      })
    }
  }
  return true
}

function applyNavigationScroll(meta: NavigationMeta): void {
  if (!meta.hash || !scrollToHash(meta.hash)) {
    const target = meta.restoreScroll !== null ? meta.restoreScroll : 0
    withoutSmoothScroll(() => {
      window.scrollTo(0, target)
    })
  }
  if (meta.focus && mainRef.value) {
    mainRef.value.focus({ preventScroll: true })
  }
  updateScrollState()
}

function getAnnouncer(): HTMLElement | null {
  let element = document.getElementById('route-announcer')
  if (!element) {
    element = document.createElement('div')
    element.id = 'route-announcer'
    element.className = 'sr-only'
    element.setAttribute('aria-live', 'polite')
    element.setAttribute('role', 'status')
    document.body.appendChild(element)
  }
  return element
}

function announceNavigation(meta: NavigationMeta): void {
  const announcer = getAnnouncer()
  if (!announcer) return
  if (meta.sameRoute && meta.hash) return
  let message: string
  if (site.status === 'error') {
    message = 'Unable to load site'
  } else if (site.notFound) {
    message = `Page not found: ${site.currentPath || ''}`
  } else if (site.chunkStatus === 'error') {
    message = 'Unable to load page'
  } else {
    const title = site.primaryEntry?.title || site.currentRoute?.title || 'Page'
    const name = site.siteName || site.metadata.title || ''
    message = name && title !== name ? `${title} — ${name} loaded` : `${title} loaded`
  }
  announcer.textContent = message
}

function updateScrollState(): void {
  if (typeof document === 'undefined') return
  const doc = document.documentElement
  const max = doc.scrollHeight - window.innerHeight
  const y = window.scrollY || doc.scrollTop || 0
  progress.value = max > 0 ? Math.min(100, Math.max(0, (y / max) * 100)) : 0
  showProgress.value = y > 48
  site.rememberScroll(y)
  updateActiveHeading(y)
}

function updateActiveHeading(y: number): void {
  if (ui.headings.length === 0) {
    if (ui.activeHeadingId !== null) ui.setActiveHeading(null)
    return
  }
  const topbar = document.querySelector('.site-topbar')
  const topbarHeight = topbar instanceof HTMLElement
    ? topbar.getBoundingClientRect().height
    : 64
  const rootStyles = getComputedStyle(document.documentElement)
  const scrollPadding = Number.parseFloat(rootStyles.scrollPaddingTop)
  const firstHeading = document.getElementById(ui.headings[0].id)
  const scrollMargin = firstHeading
    ? Number.parseFloat(getComputedStyle(firstHeading).scrollMarginTop)
    : Number.NaN
  const offset = Number.isFinite(scrollPadding) &&
    Number.isFinite(scrollMargin)
    ? Math.max(topbarHeight + 28, scrollPadding + scrollMargin + 12)
    : topbarHeight + 28
  let active: string | null = null
  for (const heading of ui.headings) {
    const element = document.getElementById(heading.id)
    if (!element) continue
    const top = element.getBoundingClientRect().top
    if (top <= offset) active = heading.id
    else break
  }
  if (active === null && y <= 4) active = ui.headings[0]?.id ?? null
  if (active !== ui.activeHeadingId) ui.setActiveHeading(active)
}

function onScroll(): void {
  if (scrollRaf) return
  scrollRaf = window.requestAnimationFrame(() => {
    scrollRaf = 0
    updateScrollState()
  })
}

function onDocumentClick(event: MouseEvent): void {
  if (event.defaultPrevented || event.button !== 0) return
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
  const target = event.target as Element | null
  const anchor = target?.closest?.('a[href]') as HTMLAnchorElement | null
  if (!anchor) return
  if (anchor.target && anchor.target !== '_self') return
  if (anchor.hasAttribute('download')) return
  const href = anchor.getAttribute('href') ?? ''
  if (!href || href.startsWith('#')) return
  if (isExternalHref(href)) return
  let url: URL
  try {
    url = new URL(href, window.location.href)
  } catch {
    return
  }
  if (url.origin !== window.location.origin) return
  const resolution = resolveRoute({
    pathname: url.pathname,
    routes: site.routes,
    redirects: site.bundle?.redirects ?? [],
    startRoute: site.startRoute,
    basePath: site.boot.basePath,
  })
  const htmlLike = !isFileAssetHref(url.pathname)
  if (!resolution.route && !htmlLike) return
  event.preventDefault()
  ui.closeOverlays()
  void site.navigate(`${url.pathname}${url.search}${url.hash}`, { kind: 'push' })
}

function onKeydown(event: KeyboardEvent): void {
  const key = event.key.toLowerCase()
  const modified = event.metaKey || event.ctrlKey
  if (modified && key === 'k') {
    event.preventDefault()
    ui.toggleSearch()
    return
  }
  if (key === 'escape') {
    if (ui.searchOpen) {
      ui.closeSearch()
    } else if (ui.sidebarOpen) {
      ui.closeSidebar()
    }
    return
  }
  const target = event.target as HTMLElement | null
  const tag = target?.tagName?.toLowerCase()
  const editing =
    tag === 'input' || tag === 'textarea' || tag === 'select' ||
    Boolean(target?.isContentEditable)
  if (
    !modified && !event.altKey && !editing &&
    (event.key === '[' || event.key === ']')
  ) {
    const neighbor = event.key === '[' ? site.previousRoute : site.nextRoute
    if (neighbor) {
      event.preventDefault()
      void site.navigate(neighbor.path, { kind: 'push' })
    }
    return
  }
  if (key === '/' && !modified && !event.altKey && !ui.searchOpen) {
    if (editing) return
    event.preventDefault()
    ui.openSearch()
  }
}

function onPopState(): void {
  void site.handlePopState()
}

function onHashChange(): void {
  if (window.location.hash) scrollToHash(window.location.hash)
  updateScrollState()
}

async function retryBundle(): Promise<void> {
  await site.reload()
}

async function retryRoute(): Promise<void> {
  await site.retryRoute()
}

onMounted(() => {
  theme.startListening()
  if (props.initialize) void site.init()
  applyShellLabels()
  document.addEventListener('click', onDocumentClick)
  document.addEventListener('keydown', onKeydown)
  window.addEventListener('popstate', onPopState)
  window.addEventListener('hashchange', onHashChange)
  window.addEventListener('scroll', onScroll, { passive: true })
  if (site.bundle) theme.setBundle(site.bundle)
})

/** Localize the static shell's skip link from the profile labels. */
function applyShellLabels(): void {
  const link = document.querySelector<HTMLAnchorElement>('a.skip-link')
  if (!link) return
  const label = theme.branding.labels.skip_to_content
  if (label) link.textContent = label
}

onBeforeUnmount(() => {
  theme.stopListening()
  document.removeEventListener('click', onDocumentClick)
  document.removeEventListener('keydown', onKeydown)
  window.removeEventListener('popstate', onPopState)
  window.removeEventListener('hashchange', onHashChange)
  window.removeEventListener('scroll', onScroll)
  if (scrollRaf) {
    window.cancelAnimationFrame(scrollRaf)
    scrollRaf = 0
  }
  document.body.classList.remove('search-open')
})

defineExpose({ mainRef })
</script>
