<template>
  <header class="site-topbar" role="banner">
    <div class="topbar-left">
      <button
        v-if="hasNavigation"
        type="button"
        class="icon-button nav-toggle"
        :aria-label="ui.sidebarOpen ? 'Close navigation menu' : 'Open navigation menu'"
        aria-controls="site-sidebar"
        :aria-expanded="ui.sidebarOpen"
        data-nav-toggle
        @click="ui.toggleSidebar()"
      >
        <svg v-if="ui.sidebarOpen" class="icon" viewBox="0 0 24 24" aria-hidden="true">
          <path d="M6 6l12 12M18 6L6 18" />
        </svg>
        <svg v-else class="icon" viewBox="0 0 24 24" aria-hidden="true">
          <path d="M4 7h16M4 12h16M4 17h16" />
        </svg>
      </button>

      <a class="site-brand" :href="homeHref" :aria-label="brandLabel">
        <span class="site-brand-mark" :class="{ 'has-logo': Boolean(branding.logoSrc) }" aria-hidden="true">
          <img
            v-if="branding.logoSrc"
            class="site-brand-logo"
            :src="branding.logoSrc"
            :alt="branding.logoAlt"
            data-brand-logo
            @error="logoFailed = true"
          />
          <svg v-if="!branding.logoSrc || logoFailed" viewBox="0 0 24 24">
            <path d="M4 5.5A2.5 2.5 0 0 1 6.5 3H20v15.5A2.5 2.5 0 0 0 17.5 16H6.5A2.5 2.5 0 0 0 4 18.5v-13Z" />
            <path d="M4 18.5A2.5 2.5 0 0 1 6.5 16H20" />
            <path d="M8.5 7.5h7M8.5 11h5" />
          </svg>
        </span>
        <span class="site-brand-text">
          <span class="site-brand-name" :title="branding.name">{{ branding.name }}</span>
          <span v-if="branding.tagline" class="site-brand-subtitle">{{ branding.tagline }}</span>
        </span>
      </a>

      <nav
        v-if="crumbs.length > 1"
        class="topbar-breadcrumbs"
        aria-label="Breadcrumb"
      >
        <ol class="topbar-crumb-list">
          <li
            v-for="(crumb, index) in crumbs"
            :key="crumb.id || `${index}-${crumb.title}`"
            class="topbar-crumb"
            :class="{ 'is-current': index === crumbs.length - 1 }"
          >
            <a
              v-if="crumb.route && index < crumbs.length - 1"
              class="topbar-crumb-link"
              :href="crumb.route"
            >{{ crumb.title }}</a>
            <span v-else class="topbar-crumb-text">{{ crumb.title }}</span>
          </li>
        </ol>
      </nav>
    </div>

    <div class="topbar-right">
      <button
        v-if="branding.searchEnabled"
        type="button"
        class="search-trigger"
        :aria-label="`${branding.labels.search} this site`"
        aria-keyshortcuts="Control+K Meta+K /"
        data-search-trigger
        @click="ui.openSearch()"
      >
        <svg class="icon" viewBox="0 0 24 24" aria-hidden="true">
          <circle cx="11" cy="11" r="7" />
          <path d="M20 20l-3.2-3.2" />
        </svg>
        <span class="search-trigger-label">{{ branding.labels.search }}</span>
        <span class="search-trigger-key" aria-hidden="true">{{ shortcutLabel }}</span>
      </button>

      <div v-if="site.variantAxes.length" class="variant-controls">
        <label
          v-for="axis in site.variantAxes"
          :key="axis.name"
          class="variant-control"
        >
          <span class="variant-label">{{ axis.label || axis.name }}</span>
          <select
            class="variant-select"
            :name="axis.name"
            :value="site.variantValue(axis.name) ?? ''"
            :aria-label="`${axis.label || axis.name} selector`"
            :data-variant-axis="axis.name"
            @change="onVariantChange(axis, $event)"
          >
            <option v-if="!site.variantValue(axis.name)" value="" disabled>
              Select {{ axis.label || axis.name }}
            </option>
            <option
              v-for="value in axis.values ?? []"
              :key="value.value"
              :value="value.value"
            >
              {{ value.label || value.value }}{{ value.prerelease ? ' (prerelease)' : '' }}
            </option>
          </select>
        </label>
      </div>

      <ThemeToggle />
    </div>
  </header>
</template>

<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import type { VariantIndex } from '../types'
import type { BreadcrumbItem } from '../types'
import { useSiteStore } from '../stores/siteStore'
import { useSiteUiStore } from '../stores/uiStore'
import { useThemeStore } from '../stores/themeStore'
import ThemeToggle from './ThemeToggle.vue'

const site = useSiteStore()
const ui = useSiteUiStore()
const theme = useThemeStore()
const logoFailed = ref(false)

const branding = computed(() => theme.branding)
watch(
  () => branding.value.logoSrc,
  () => {
    logoFailed.value = false
  },
)

const hasNavigation = computed(
  () => (site.navigationTree?.entries?.length ?? 0) > 0,
)
const homeHref = computed(() => site.startRoute || '/')
const brandLabel = computed(
  () => `${branding.value.name}${branding.value.tagline ? ` — ${branding.value.tagline}` : ''}`,
)
const crumbs = computed<BreadcrumbItem[]>(() => {
  const raw = site.primaryEntry?.breadcrumb ?? []
  const out: BreadcrumbItem[] = []
  for (const crumb of raw) {
    const key = (crumb.title ?? '').trim().toLowerCase()
    const previous = out[out.length - 1]
    if (previous && key && (previous.title ?? '').trim().toLowerCase() === key) {
      if (crumb.route) out[out.length - 1] = crumb
      continue
    }
    out.push(crumb)
  }
  return out
})
const shortcutLabel = computed(() => {
  if (typeof navigator === 'undefined') return 'Ctrl K'
  const platform = navigator.platform || navigator.userAgent || ''
  return /Mac|iPhone|iPad/i.test(platform) ? '⌘ K' : 'Ctrl K'
})

function onVariantChange(axis: VariantIndex, event: Event): void {
  const select = event.target as HTMLSelectElement
  const value = (axis.values ?? []).find((item) => item.value === select.value)
  if (!value) return
  void site.navigateVariant(axis, value)
}
</script>

<style scoped>
.site-topbar {
  position: sticky; top: 0; z-index: 40;
  display: flex; align-items: center; justify-content: space-between;
  gap: 0.75rem; min-height: var(--site-topbar-height);
  padding: 0 1rem;
  background: var(--site-topbar-bg);
  color: var(--site-topbar-text, var(--site-text));
  border-bottom: 1px solid var(--site-border);
  backdrop-filter: saturate(180%) blur(12px);
}
.topbar-left, .topbar-right { display: flex; align-items: center; gap: 0.5rem; min-width: 0; }
.topbar-left { flex: 1; min-width: 0; }
.topbar-right { flex-shrink: 0; }
.icon-button {
  display: inline-flex; align-items: center; justify-content: center;
  width: 36px; height: 36px; border-radius: 10px; border: 1px solid transparent;
  background: transparent; color: var(--site-topbar-muted, var(--site-text-muted)); cursor: pointer;
  transition: background-color 0.15s ease, color 0.15s ease;
}
.icon-button:hover { background: var(--site-topbar-hover, var(--site-surface-2)); color: var(--site-topbar-text, var(--site-text)); }
.icon-button:focus-visible { outline: 2px solid var(--site-topbar-focus, var(--site-accent)); outline-offset: 2px; }
.icon { width: 18px; height: 18px; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; }
.nav-toggle { display: inline-flex; }
@media (min-width: 1024px) { .nav-toggle { display: none; } }

.site-brand {
  display: inline-flex; align-items: center; gap: 0.6rem;
  color: var(--site-topbar-text, var(--site-text-heading)); text-decoration: none; min-width: 0;
  border-radius: 8px;
}
.site-brand:focus-visible { outline: 2px solid var(--site-topbar-focus, var(--site-accent)); outline-offset: 4px; }
.site-brand-mark {
  display: inline-flex; align-items: center; justify-content: center;
  width: 30px; height: 30px; border-radius: 8px;
  background: var(--site-brand-accent-soft, var(--site-accent-soft));
  color: var(--site-topbar-text, var(--site-accent));
  flex-shrink: 0;
}
.site-brand-mark.has-logo {
  width: auto; min-width: 30px; max-width: 9.5rem;
  background: transparent; border-radius: 0;
}
.site-brand-logo {
  display: block; height: 30px; width: auto; max-width: 9.5rem; object-fit: contain;
}
.site-brand-mark svg { width: 19px; height: 19px; fill: none; stroke: currentColor; stroke-width: 1.6; stroke-linecap: round; stroke-linejoin: round; }
.site-brand-text { display: flex; flex-direction: column; min-width: 0; }
.site-brand-name { font-size: 0.95rem; font-weight: 700; letter-spacing: -0.01em; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.site-brand-subtitle {
  font-size: 0.68rem; color: var(--site-topbar-muted, var(--site-text-muted));
  white-space: nowrap; overflow: hidden; text-overflow: ellipsis;
}

.topbar-breadcrumbs { display: none; min-width: 0; flex: 1; margin-left: 0.75rem; padding-left: 0.85rem; border-left: 1px solid var(--site-topbar-border, var(--site-border)); }
@media (min-width: 1024px) { .topbar-breadcrumbs { display: block; } }
.topbar-crumb-list {
  display: flex; align-items: center; gap: 0.15rem; flex-wrap: nowrap;
  list-style: none; margin: 0; padding: 0; overflow: hidden;
  font-size: 0.78rem; color: var(--site-topbar-muted, var(--site-text-muted));
}
.topbar-crumb { display: inline-flex; align-items: center; min-width: 0; white-space: nowrap; }
.topbar-crumb + .topbar-crumb::before {
  content: '/'; margin: 0 0.45rem; opacity: 0.45;
}
.topbar-crumb-link, .topbar-crumb-text { overflow: hidden; text-overflow: ellipsis; max-width: 16rem; border-radius: 4px; }
.topbar-crumb-link { color: inherit; text-decoration: none; }
.topbar-crumb-link:hover { color: var(--site-topbar-text, var(--site-text)); text-decoration: underline; }
.topbar-crumb-link:focus-visible { outline: 2px solid var(--site-topbar-focus, var(--site-accent)); outline-offset: 2px; }
.topbar-crumb.is-current .topbar-crumb-text { color: var(--site-topbar-text, var(--site-text)); font-weight: 600; }
@media (max-width: 1023px) { .topbar-crumb { display: none; } .topbar-crumb:last-child { display: inline-flex; } .topbar-crumb:last-child::before { content: ''; margin: 0; } }

.search-trigger {
  display: inline-flex; align-items: center; gap: 0.5rem;
  min-height: 36px; padding: 0 0.6rem 0 0.7rem;
  border-radius: 10px; border: 1px solid var(--site-topbar-border, var(--site-border));
  background: var(--site-topbar-control-bg, var(--site-surface));
  color: var(--site-topbar-muted, var(--site-text-muted));
  font: inherit; font-size: 0.82rem; cursor: pointer;
  transition: border-color 0.15s ease, color 0.15s ease, background-color 0.15s ease;
}
.search-trigger:hover { color: var(--site-topbar-text, var(--site-text)); border-color: var(--site-border-strong); background: var(--site-topbar-hover, var(--site-surface-2)); }
.search-trigger:focus-visible { outline: 2px solid var(--site-topbar-focus, var(--site-accent)); outline-offset: 2px; }
.search-trigger-key {
  display: inline-flex; align-items: center; padding: 0.05rem 0.35rem;
  border-radius: 5px; border: 1px solid var(--site-topbar-border, var(--site-border));
  font-size: 0.68rem; font-family: var(--site-font-mono);
  color: var(--site-topbar-muted, var(--site-text-muted));
  background: var(--site-topbar-hover, var(--site-surface-2));
  white-space: nowrap;
}
.variant-controls { display: flex; align-items: center; gap: 0.5rem; }
.variant-control { display: inline-flex; align-items: center; gap: 0.35rem; }
.variant-label { font-size: 0.7rem; text-transform: uppercase; letter-spacing: 0.06em; color: var(--site-topbar-muted, var(--site-text-muted)); white-space: nowrap; }
.variant-select {
  max-width: 9rem; padding: 0.32rem 0.45rem;
  border-radius: 8px; border: 1px solid var(--site-topbar-border, var(--site-border));
  background: var(--site-topbar-control-bg, var(--site-surface)); color: var(--site-topbar-text, var(--site-text));
  font: inherit; font-size: 0.8rem; cursor: pointer;
}
.variant-select:focus-visible { outline: 2px solid var(--site-topbar-focus, var(--site-accent)); outline-offset: 1px; }
.variant-select option { color: var(--site-text); background: var(--site-surface); }

@media (max-width: 900px) {
  .site-brand-subtitle { display: none; }
  .search-trigger-label, .search-trigger-key { display: none; }
  .search-trigger { padding: 0; width: 36px; justify-content: center; }
  .variant-label { display: none; }
  .variant-select { max-width: 6.5rem; }
}
@media (max-width: 640px) {
  .site-topbar { padding: 0 0.65rem; gap: 0.4rem; }
  .site-brand-name { font-size: 0.88rem; max-width: 9rem; }
  .variant-controls { gap: 0.3rem; }
  .variant-select { max-width: 5.6rem; font-size: 0.76rem; }
}
</style>
