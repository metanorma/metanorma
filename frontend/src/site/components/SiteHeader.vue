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
        <span class="site-brand-mark" aria-hidden="true">
          <svg viewBox="0 0 24 24">
            <path d="M4 5.5A2.5 2.5 0 0 1 6.5 3H20v15.5A2.5 2.5 0 0 0 17.5 16H6.5A2.5 2.5 0 0 0 4 18.5v-13Z" />
            <path d="M4 18.5A2.5 2.5 0 0 1 6.5 16H20" />
            <path d="M8.5 7.5h7M8.5 11h5" />
          </svg>
        </span>
        <span class="site-brand-text">
          <span class="site-brand-name">{{ brandName }}</span>
          <span v-if="subtitle" class="site-brand-subtitle">{{ subtitle }}</span>
        </span>
      </a>
    </div>

    <div class="topbar-right">
      <button
        type="button"
        class="search-trigger"
        aria-label="Search this site"
        aria-keyshortcuts="Control+K Meta+K /"
        data-search-trigger
        @click="ui.openSearch()"
      >
        <svg class="icon" viewBox="0 0 24 24" aria-hidden="true">
          <circle cx="11" cy="11" r="7" />
          <path d="M20 20l-3.2-3.2" />
        </svg>
        <span class="search-trigger-label">Search</span>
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
import { computed } from 'vue'
import type { VariantIndex } from '../types'
import { useSiteStore } from '../stores/siteStore'
import { useSiteUiStore } from '../stores/uiStore'
import ThemeToggle from './ThemeToggle.vue'

const site = useSiteStore()
const ui = useSiteUiStore()

const hasNavigation = computed(
  () => (site.navigationTree?.entries?.length ?? 0) > 0,
)
const homeHref = computed(() => site.startRoute || '/')
const brandName = computed(
  () => site.siteName || site.metadata.title || 'Documentation',
)
const subtitle = computed(() => {
  const title = site.metadata.title || ''
  const name = site.siteName || ''
  if (name && title && title !== name) return title
  return ''
})
const brandLabel = computed(
  () => `${brandName.value}${subtitle.value ? ` — ${subtitle.value}` : ''}`,
)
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
  border-bottom: 1px solid var(--site-border);
  backdrop-filter: saturate(180%) blur(12px);
}
.topbar-left, .topbar-right { display: flex; align-items: center; gap: 0.5rem; min-width: 0; }
.topbar-right { flex-shrink: 0; }
.icon-button {
  display: inline-flex; align-items: center; justify-content: center;
  width: 36px; height: 36px; border-radius: 10px; border: 1px solid transparent;
  background: transparent; color: var(--site-text-muted); cursor: pointer;
  transition: background-color 0.15s ease, color 0.15s ease;
}
.icon-button:hover { background: var(--site-surface-2); color: var(--site-text); }
.icon-button:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 2px; }
.icon { width: 18px; height: 18px; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; }
.nav-toggle { display: inline-flex; }
@media (min-width: 1024px) { .nav-toggle { display: none; } }

.site-brand {
  display: inline-flex; align-items: center; gap: 0.6rem;
  color: var(--site-text-heading); text-decoration: none; min-width: 0;
  border-radius: 8px;
}
.site-brand:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 4px; }
.site-brand-mark {
  display: inline-flex; align-items: center; justify-content: center;
  width: 30px; height: 30px; border-radius: 8px;
  background: var(--site-accent-soft); color: var(--site-accent);
  flex-shrink: 0;
}
.site-brand-mark svg { width: 19px; height: 19px; fill: none; stroke: currentColor; stroke-width: 1.6; stroke-linecap: round; stroke-linejoin: round; }
.site-brand-text { display: flex; flex-direction: column; min-width: 0; }
.site-brand-name { font-size: 0.95rem; font-weight: 700; letter-spacing: -0.01em; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.site-brand-subtitle { font-size: 0.68rem; color: var(--site-text-muted); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }

.search-trigger {
  display: inline-flex; align-items: center; gap: 0.5rem;
  min-height: 36px; padding: 0 0.6rem 0 0.7rem;
  border-radius: 10px; border: 1px solid var(--site-border);
  background: var(--site-surface); color: var(--site-text-muted);
  font: inherit; font-size: 0.82rem; cursor: pointer;
  transition: border-color 0.15s ease, color 0.15s ease, background-color 0.15s ease;
}
.search-trigger:hover { color: var(--site-text); border-color: var(--site-border-strong); background: var(--site-surface-2); }
.search-trigger:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 2px; }
.search-trigger-key {
  display: inline-flex; align-items: center; padding: 0.05rem 0.35rem;
  border-radius: 5px; border: 1px solid var(--site-border);
  font-size: 0.68rem; font-family: var(--site-font-mono);
  color: var(--site-text-muted); background: var(--site-surface-2);
  white-space: nowrap;
}
.variant-controls { display: flex; align-items: center; gap: 0.5rem; }
.variant-control { display: inline-flex; align-items: center; gap: 0.35rem; }
.variant-label { font-size: 0.7rem; text-transform: uppercase; letter-spacing: 0.06em; color: var(--site-text-muted); white-space: nowrap; }
.variant-select {
  max-width: 9rem; padding: 0.32rem 0.45rem;
  border-radius: 8px; border: 1px solid var(--site-border);
  background: var(--site-surface); color: var(--site-text);
  font: inherit; font-size: 0.8rem; cursor: pointer;
}
.variant-select:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 1px; }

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
