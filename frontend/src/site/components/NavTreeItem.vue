<template>
  <li
    class="nav-item"
    :data-depth="depth"
    :class="{
      'is-current': isCurrent,
      'is-active-trail': isActiveTrail,
      'has-children': hasChildren,
      'is-expanded': expanded,
    }"
  >
    <div class="nav-row">
      <button
        v-if="hasChildren"
        type="button"
        class="nav-toggle"
        :aria-expanded="expanded"
        :aria-controls="childrenId"
        :aria-label="`${expanded ? 'Collapse' : 'Expand'} ${label}`"
        @click="expanded = !expanded"
      >
        <svg class="chevron" :class="{ 'is-open': expanded }" viewBox="0 0 24 24" aria-hidden="true">
          <path d="M9 6l6 6-6 6" />
        </svg>
      </button>
      <span v-else class="nav-spacer" aria-hidden="true"></span>

      <a
        v-if="hasRoute"
        class="nav-link"
        :href="entry.route"
        :aria-current="isCurrent ? 'page' : undefined"
        :data-nav-route="entry.route"
        @click="$emit('navigate')"
      >
        <span class="nav-link-text">{{ label }}</span>
        <span v-if="entry.kind" class="nav-kind" aria-hidden="true">{{ entry.kind }}</span>
      </a>
      <span v-else class="nav-label">{{ label }}</span>
    </div>

    <ul
      v-if="hasChildren"
      v-show="expanded"
      :id="childrenId"
      class="nav-children"
      role="list"
    >
      <NavTreeItem
        v-for="(child, index) in entry.children"
        :key="childKey(child, index)"
        :entry="child"
        :depth="depth + 1"
        :current-route="currentRoute"
      />
    </ul>
  </li>
</template>

<script setup lang="ts">
import { computed, getCurrentInstance, ref, watch } from 'vue'
import type { NavigationEntry } from '../types'
import { normalizeHrefPath } from '../utils/routing'

const props = defineProps<{
  entry: NavigationEntry
  depth: number
  currentRoute: string
}>()

defineEmits<{ navigate: [] }>()

const instanceUid = getCurrentInstance()?.uid ?? 0
const childrenId = `nav-children-${instanceUid}`
const expanded = ref(props.depth === 0)

const label = computed(() => props.entry.label || props.entry.title || 'Untitled')
const children = computed(() => props.entry.children ?? [])
const hasChildren = computed(() => children.value.length > 0)
const hasRoute = computed(() => Boolean(props.entry.route))
const normalizedRoute = computed(() => normalizeHrefPath(props.entry.route ?? ''))
const isCurrent = computed(
  () => hasRoute.value && props.currentRoute !== '' && normalizedRoute.value === props.currentRoute,
)

function subtreeHasRoute(entry: NavigationEntry, route: string): boolean {
  if (route === '') return false
  if (entry.route && normalizeHrefPath(entry.route) === route) return true
  return (entry.children ?? []).some((child) => subtreeHasRoute(child, route))
}

const isActiveTrail = computed(
  () => subtreeHasRoute(props.entry, props.currentRoute) && !isCurrent.value,
)

watch(
  () => props.currentRoute,
  (route) => {
    if (subtreeHasRoute(props.entry, route)) expanded.value = true
  },
  { immediate: true },
)

function childKey(child: NavigationEntry, index: number): string {
  return `${child.route || child.label || 'child'}-${index}`
}
</script>

<style scoped>
.nav-item { list-style: none; }
.nav-row {
  display: flex; align-items: center; gap: 0.15rem;
  border-radius: 8px;
  transition: background-color 0.12s ease;
}
.nav-row:hover { background: var(--site-surface-2); }
.nav-toggle {
  display: inline-flex; align-items: center; justify-content: center;
  width: 24px; height: 28px; flex-shrink: 0;
  border: 0; border-radius: 6px; padding: 0;
  background: transparent; color: var(--site-text-muted); cursor: pointer;
}
.nav-toggle:hover { color: var(--site-text); background: var(--site-surface-3); }
.nav-toggle:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 1px; }
.chevron {
  width: 14px; height: 14px; fill: none; stroke: currentColor;
  stroke-width: 2; stroke-linecap: round; stroke-linejoin: round;
  transition: transform 0.16s ease;
}
.chevron.is-open { transform: rotate(90deg); }
.nav-spacer { width: 24px; flex-shrink: 0; }
.nav-link, .nav-label {
  flex: 1; min-width: 0; display: flex; align-items: center; justify-content: space-between;
  gap: 0.5rem; padding: 0.38rem 0.45rem;
  border-radius: 8px;
  font-size: 0.84rem; line-height: 1.35;
  color: var(--site-text); text-decoration: none;
}
.nav-label { color: var(--site-text-muted); font-weight: 600; }
.nav-link:hover { color: var(--site-text-heading); }
.nav-link:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 1px; }
.nav-link-text { overflow-wrap: anywhere; }
.nav-kind {
  font-size: 0.62rem; text-transform: uppercase; letter-spacing: 0.04em;
  color: var(--site-text-subtle); opacity: 0;
  transition: opacity 0.12s ease; flex-shrink: 0;
}
.nav-link:hover .nav-kind, .nav-link:focus-visible .nav-kind { opacity: 1; }
.nav-link[aria-current='page'] {
  background: var(--site-accent-soft);
  color: var(--site-accent);
  font-weight: 650;
}
.nav-link[aria-current='page'] .nav-kind { opacity: 0.8; color: inherit; }
.is-active-trail > .nav-row > .nav-link { color: var(--site-accent); font-weight: 600; }
.is-active-trail > .nav-row > .nav-label { color: var(--site-text); }
.nav-children {
  list-style: none; margin: 0.05rem 0 0.15rem 0;
  padding: 0 0 0 0.55rem;
  border-left: 1px solid var(--site-border);
}
.nav-item[data-depth='0'] > .nav-children { margin-left: 0.65rem; }
</style>
