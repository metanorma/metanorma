<template>
  <nav
    id="site-sidebar"
    class="site-sidebar"
    :class="{ 'is-open': ui.sidebarOpen }"
    aria-label="Site navigation"
  >
    <div class="sidebar-header">
      <p class="sidebar-eyebrow">{{ treeTitle }}</p>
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
    <div class="sidebar-scroll">
      <ul v-if="rootEntries.length" class="nav-tree" role="list">
        <NavTreeItem
          v-for="(entry, index) in rootEntries"
          :key="entryKey(entry, index)"
          :entry="entry"
          :depth="0"
          :current-route="currentRoutePath"
        />
      </ul>
      <p v-else class="sidebar-empty">No navigation entries for this view.</p>
    </div>
  </nav>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import type { NavigationEntry } from '../types'
import { normalizeHrefPath } from '../utils/routing'
import { useSiteStore } from '../stores/siteStore'
import { useSiteUiStore } from '../stores/uiStore'
import NavTreeItem from './NavTreeItem.vue'

const site = useSiteStore()
const ui = useSiteUiStore()

const rootEntries = computed<NavigationEntry[]>(() => site.navigationTree?.entries ?? [])
const treeTitle = computed(() => {
  const title = site.navigationTree?.title || ''
  return title && title.length <= 42 ? title : 'Contents'
})
const currentRoutePath = computed(() => normalizeHrefPath(site.currentRoute?.path ?? ''))

function entryKey(entry: NavigationEntry, index: number): string {
  return `${entry.route || entry.label || 'entry'}-${index}`
}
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
  padding: 0.9rem 1rem 0.65rem 1.15rem;
}
.sidebar-eyebrow {
  margin: 0; font-size: 0.7rem; font-weight: 700; text-transform: uppercase;
  letter-spacing: 0.09em; color: var(--site-text-muted);
  overflow: hidden; text-overflow: ellipsis; white-space: nowrap;
}
.icon-button {
  display: inline-flex; align-items: center; justify-content: center;
  width: 32px; height: 32px; border-radius: 8px; border: 1px solid transparent;
  background: transparent; color: var(--site-text-muted); cursor: pointer;
}
.icon-button.sidebar-close { display: none; }
.icon-button:hover { background: var(--site-surface-2); color: var(--site-text); }
.icon-button:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 2px; }
.icon { width: 17px; height: 17px; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; }
.sidebar-scroll { flex: 1; overflow-y: auto; padding: 0 0.65rem 1.5rem 0.75rem; }
.nav-tree { list-style: none; margin: 0; padding: 0; }
.sidebar-empty { font-size: 0.82rem; color: var(--site-text-muted); padding: 0.5rem 0.5rem; }

@media (max-width: 1023px) {
  .site-sidebar {
    position: fixed; top: 0; left: 0; height: 100vh; height: 100dvh;
    width: min(85vw, var(--site-sidebar-width));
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
