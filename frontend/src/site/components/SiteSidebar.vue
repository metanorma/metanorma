<template>
  <nav
    id="site-sidebar"
    class="site-sidebar"
    :class="{ 'is-open': ui.sidebarOpen }"
    aria-label="Site navigation"
  >
    <div class="sidebar-header">
      <div class="sidebar-heading">
        <p class="sidebar-eyebrow">{{ collectionLabel }}</p>
        <span class="sidebar-count" aria-live="polite">{{ countLabel }}</span>
      </div>
      <button
        type="button"
        class="icon-button sidebar-close"
        aria-label="Close navigation menu"
        @click="ui.closeSidebar()"
      >
        <svg class="icon" viewBox="0 0 24 24" aria-hidden="true">
          <path d="M6 6l12 12M18 6L6 18" />
        </svg>
      </button>
    </div>
    <div class="sidebar-filter">
      <svg class="sidebar-filter-icon" viewBox="0 0 24 24" aria-hidden="true">
        <circle cx="11" cy="11" r="7" />
        <path d="M20 20l-3.2-3.2" />
      </svg>
      <input
        v-model="filterQuery"
        class="sidebar-filter-input"
        type="search"
        :placeholder="filterPlaceholder"
        :aria-label="filterPlaceholder"
        data-nav-filter
      />
      <button
        v-if="filterQuery"
        type="button"
        class="sidebar-filter-clear"
        :aria-label="`Clear ${collectionLabel.toLowerCase()} filter`"
        @click="filterQuery = ''"
      >
        <svg class="icon" viewBox="0 0 24 24" aria-hidden="true">
          <path d="M6 6l12 12M18 6L6 18" />
        </svg>
      </button>
    </div>
    <div ref="scrollRef" class="sidebar-scroll">
      <ul v-if="filteredEntries.length" class="nav-tree" role="list">
        <NavTreeItem
          v-for="(entry, index) in filteredEntries"
          :key="entryKey(entry, index)"
          :entry="entry"
          :depth="0"
          :current-route="currentRoutePath"
          :force-expanded="isFiltering"
        />
      </ul>
      <p v-else class="sidebar-empty">
        No {{ collectionLabel.toLowerCase() }} match “{{ filterQuery.trim() }}”.
      </p>
    </div>
  </nav>
</template>

<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import type { NavigationEntry } from '../types'
import { normalizeHrefPath } from '../utils/routing'
import {
  compactNavigationEntries,
  countRoutableEntries,
  filterNavigationEntries,
} from '../utils/navigation'
import { useSiteStore } from '../stores/siteStore'
import { useSiteUiStore } from '../stores/uiStore'
import { useThemeStore } from '../stores/themeStore'
import NavTreeItem from './NavTreeItem.vue'

const site = useSiteStore()
const ui = useSiteUiStore()
const theme = useThemeStore()

const filterQuery = ref('')
const scrollRef = ref<HTMLElement | null>(null)

const collectionLabel = computed(() => {
  const labels = theme.branding.labels
  return labels.documents || labels.contents || 'Contents'
})
const filterPlaceholder = computed(
  () => `Filter ${collectionLabel.value.toLowerCase()}…`,
)

const rootEntries = computed<NavigationEntry[]>(
  () => compactNavigationEntries(site.navigationTree?.entries ?? []),
)
const filteredEntries = computed<NavigationEntry[]>(() =>
  filterNavigationEntries(rootEntries.value, filterQuery.value),
)
const isFiltering = computed(() => filterQuery.value.trim().length > 0)
const totalCount = computed(() => countRoutableEntries(rootEntries.value))
const visibleCount = computed(() =>
  countRoutableEntries(filteredEntries.value),
)
const countLabel = computed(() => {
  if (isFiltering.value) return `${visibleCount.value}/${totalCount.value}`
  return `${totalCount.value} ${totalCount.value === 1 ? 'page' : 'pages'}`
})
const currentRoutePath = computed(() =>
  normalizeHrefPath(site.currentRoute?.path ?? ''),
)

function entryKey(entry: NavigationEntry, index: number): string {
  return `${entry.route || entry.label || 'entry'}-${index}`
}

function scrollCurrentIntoView(): void {
  void nextTick(() => {
    const container = scrollRef.value
    if (!container) return
    const current = container.querySelector(
      'a[aria-current="page"]',
    ) as HTMLElement | null
    if (current && typeof current.scrollIntoView === 'function') {
      current.scrollIntoView({ block: 'nearest' })
    }
  })
}

watch(
  () => site.currentRoute?.path ?? site.currentPath,
  () => {
    scrollCurrentIntoView()
  },
  { immediate: true },
)
</script>

<style scoped>
.site-sidebar {
  display: flex; flex-direction: column;
  width: var(--site-sidebar-width);
  position: sticky; top: var(--site-topbar-height);
  height: calc(100vh - var(--site-topbar-height));
  background: var(--site-sidebar-bg);
  border-right: 1px solid var(--site-border);
  overflow: hidden;
  z-index: 45;
}
.sidebar-header {
  display: flex; align-items: center; justify-content: space-between;
  gap: 0.5rem;
  padding: 0.9rem 0.9rem 0.6rem 1.1rem;
}
.sidebar-heading {
  display: flex; align-items: center; justify-content: space-between;
  gap: 0.5rem; min-width: 0; flex: 1;
}
.sidebar-eyebrow {
  margin: 0; font-size: 0.7rem; font-weight: 700; text-transform: uppercase;
  letter-spacing: 0.09em; color: var(--site-text-muted);
  overflow: hidden; text-overflow: ellipsis; white-space: nowrap;
}
.sidebar-count {
  flex: none;
  padding: 0.1rem 0.45rem;
  border: 1px solid var(--site-border);
  border-radius: 999px;
  background: var(--site-surface-2);
  color: var(--site-text-muted);
  font-size: 0.65rem;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
}
.sidebar-filter {
  position: relative;
  display: flex;
  align-items: center;
  padding: 0 0.75rem 0.65rem;
}
.sidebar-filter-icon {
  position: absolute;
  left: 1.15rem;
  width: 14px;
  height: 14px;
  fill: none;
  stroke: var(--site-text-subtle);
  stroke-width: 2;
  stroke-linecap: round;
  pointer-events: none;
}
.sidebar-filter-input {
  width: 100%;
  height: 2rem;
  padding: 0 1.9rem 0 2rem;
  border: 1px solid var(--site-border);
  border-radius: 8px;
  background: var(--site-surface);
  color: var(--site-text);
  font-size: 0.78rem;
}
.sidebar-filter-input::placeholder { color: var(--site-text-subtle); }
.sidebar-filter-input:focus-visible {
  outline: 2px solid var(--site-accent);
  outline-offset: 1px;
}
.sidebar-filter-clear {
  position: absolute;
  right: 1rem;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 22px;
  height: 22px;
  padding: 0;
  border: 0;
  border-radius: 6px;
  background: transparent;
  color: var(--site-text-muted);
  cursor: pointer;
}
.sidebar-filter-clear:hover { background: var(--site-surface-3); color: var(--site-text); }
.sidebar-filter-clear .icon { width: 12px; height: 12px; }
.icon-button {
  display: inline-flex; align-items: center; justify-content: center;
  width: 32px; height: 32px; border-radius: 8px; border: 1px solid transparent;
  background: transparent; color: var(--site-text-muted); cursor: pointer;
}
.icon-button.sidebar-close { display: none; }
.icon-button:hover { background: var(--site-surface-2); color: var(--site-text); }
.icon-button:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 2px; }
.icon { width: 17px; height: 17px; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; }
.sidebar-scroll { flex: 1; overflow-y: auto; padding: 0 0.55rem 1.5rem 0.6rem; }
.nav-tree { list-style: none; margin: 0; padding: 0; }
.sidebar-empty { font-size: 0.8rem; color: var(--site-text-muted); padding: 0.5rem 0.5rem; }

@media (max-width: 1023px) {
  .site-sidebar {
    position: fixed; top: 0; left: 0; height: 100vh; height: 100dvh;
    width: min(88vw, var(--site-sidebar-width));
    transform: translateX(-105%);
    transition: transform 0.22s cubic-bezier(0.4, 0, 0.2, 1);
    box-shadow: var(--site-shadow-lg);
    border-right: 1px solid var(--site-border);
    z-index: 55;
  }
  .site-sidebar.is-open { transform: translateX(0); }
  .sidebar-header { padding-top: 1rem; }
  .icon-button.sidebar-close { display: inline-flex; }
}
</style>
