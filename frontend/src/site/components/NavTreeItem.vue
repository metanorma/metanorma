<template>
  <li
    class="nav-item"
    :data-depth="depth"
    :data-kind="entry.kind || undefined"
    :data-doctype="entry.doctype || undefined"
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
        :title="tooltip || undefined"
        :aria-current="isCurrent ? 'page' : undefined"
        :data-nav-route="entry.route"
        @click="$emit('navigate')"
      >
        <span
          v-if="badge"
          class="nav-badge"
          :class="{ 'nav-badge-num': numericBadge }"
          aria-hidden="true"
        >{{ badge }}</span>
        <span class="nav-link-body">
          <span class="nav-link-text">{{ label }}</span>
          <span v-if="metaItems.length" class="nav-meta">
            <template v-for="(item, metaIndex) in metaItems" :key="`${item.kind}-${metaIndex}`">
              <span v-if="metaIndex > 0" class="nav-meta-sep" aria-hidden="true">·</span>
              <span
                v-if="item.kind === 'status'"
                class="nav-status"
                :data-status="item.value"
              >{{ item.text }}</span>
              <span v-else :class="`nav-meta-${item.kind}`">{{ item.text }}</span>
            </template>
          </span>
        </span>
        <span v-if="kindChip" class="nav-kind">{{ kindChip }}</span>
        <span
          v-if="childCount > 0"
          class="nav-count"
          :title="childCountLabel"
          aria-hidden="true"
        >{{ childCount }}</span>
      </a>
      <span v-else class="nav-label nav-link">
        <span
          v-if="badge"
          class="nav-badge"
          :class="{ 'nav-badge-num': numericBadge }"
          aria-hidden="true"
        >{{ badge }}</span>
        <span class="nav-link-body">
          <span class="nav-link-text">{{ label }}</span>
          <span v-if="metaItems.length" class="nav-meta">
            <template v-for="(item, metaIndex) in metaItems" :key="`${item.kind}-${metaIndex}`">
              <span v-if="metaIndex > 0" class="nav-meta-sep" aria-hidden="true">·</span>
              <span
                v-if="item.kind === 'status'"
                class="nav-status"
                :data-status="item.value"
              >{{ item.text }}</span>
              <span v-else :class="`nav-meta-${item.kind}`">{{ item.text }}</span>
            </template>
          </span>
        </span>
        <span v-if="childCount > 0" class="nav-count" aria-hidden="true">{{ childCount }}</span>
      </span>
    </div>

    <ul
      v-if="hasChildren"
      v-show="expanded"
      :id="childrenId"
      class="nav-children"
      role="list"
    >
      <template v-for="(group, groupIndex) in childGroups" :key="`${group.key || 'all'}-${groupIndex}`">
        <li
          v-if="group.label"
          class="nav-group-label"
          :data-doctype="group.key || undefined"
        >
          <span class="nav-group-name">{{ group.label }}</span>
          <span class="nav-group-count">{{ group.entries.length }}</span>
        </li>
        <NavTreeItem
          v-for="(child, index) in group.entries"
          :key="childKey(child, index)"
          :entry="child"
          :depth="depth + 1"
          :current-route="currentRoute"
          :force-expanded="forceExpanded"
        />
      </template>
    </ul>
  </li>
</template>

<script setup lang="ts">
import { computed, getCurrentInstance, ref, watch } from 'vue'
import type { NavigationEntry } from '../types'
import { normalizeHrefPath } from '../utils/routing'
import {
  groupNavigationChildren,
  isNumericBadge,
  navigationBadge,
  navigationKindChip,
  navigationMetaItems,
  navigationTooltip,
} from '../utils/navigation'

const props = withDefaults(
  defineProps<{
    entry: NavigationEntry
    depth: number
    currentRoute: string
    forceExpanded?: boolean
  }>(),
  { forceExpanded: false },
)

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

const badge = computed(() => navigationBadge(props.entry))
const numericBadge = computed(() => isNumericBadge(props.entry))
const metaItems = computed(() => navigationMetaItems(props.entry))
const kindChip = computed(() => navigationKindChip(props.entry))
const tooltip = computed(() => navigationTooltip(props.entry))
const childCount = computed(() => children.value.length)
const childCountLabel = computed(() => {
  const noun = (props.entry.kind ?? '').toLowerCase() === 'document' ? 'sections' : 'entries'
  return `${childCount.value} ${noun}`
})
const childGroups = computed(() => groupNavigationChildren(children.value))

function subtreeHasRoute(entry: NavigationEntry, route: string): boolean {
  if (route === '') return false
  if (entry.route && normalizeHrefPath(entry.route) === route) return true
  return (entry.children ?? []).some((child) => subtreeHasRoute(child, route))
}

const isActiveTrail = computed(
  () => subtreeHasRoute(props.entry, props.currentRoute) && !isCurrent.value,
)

watch(
  () => [props.currentRoute, props.forceExpanded] as const,
  ([route, force]) => {
    if (force || subtreeHasRoute(props.entry, route)) expanded.value = true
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
  display: flex; align-items: flex-start; gap: 0.15rem;
  border-radius: 8px;
  transition: background-color 0.12s ease;
}
.nav-row:hover { background: var(--site-surface-2); }
.nav-toggle {
  display: inline-flex; align-items: center; justify-content: center;
  width: 22px; height: 24px; flex-shrink: 0; margin-top: 0.1rem;
  border: 0; border-radius: 6px; padding: 0;
  background: transparent; color: var(--site-text-muted); cursor: pointer;
}
.nav-toggle:hover { color: var(--site-text); background: var(--site-surface-3); }
.nav-toggle:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 1px; }
.chevron {
  width: 13px; height: 13px; fill: none; stroke: currentColor;
  stroke-width: 2; stroke-linecap: round; stroke-linejoin: round;
  transition: transform 0.16s ease;
}
.chevron.is-open { transform: rotate(90deg); }
.nav-spacer { width: 22px; flex-shrink: 0; }
.nav-link, .nav-label {
  flex: 1; min-width: 0; display: flex; align-items: flex-start;
  gap: 0.4rem; padding: 0.36rem 0.45rem;
  border-radius: 8px;
  font-size: 0.84rem; line-height: 1.32;
  color: var(--site-text); text-decoration: none;
}
.nav-label { color: var(--site-text-muted); }
.nav-link:hover { color: var(--site-text-heading); }
.nav-link:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 1px; }
.nav-badge {
  flex: none; display: inline-flex; align-items: center; justify-content: center;
  min-width: 2rem; margin-top: 0.05rem; padding: 0.1rem 0.28rem;
  border-radius: 5px;
  background: var(--site-surface-3); color: var(--site-text-muted);
  font-family: var(--site-font-mono); font-size: 0.58rem;
  font-weight: 750; letter-spacing: 0.04em; line-height: 1.35;
  white-space: nowrap;
}
.nav-badge-num {
  min-width: 2.05rem;
  border: 1px solid var(--site-border);
  background: transparent;
  font-weight: 650;
}
.nav-link-body { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 0.14rem; }
.nav-link-text { font-size: 0.8rem; line-height: 1.32; overflow-wrap: anywhere; }
.nav-meta {
  display: flex; flex-wrap: wrap; align-items: center; gap: 0.26rem;
  font-size: 0.62rem; line-height: 1.3; color: var(--site-text-subtle);
  font-variant-numeric: tabular-nums;
}
.nav-meta-sep { opacity: 0.45; }
.nav-status::before {
  content: ""; display: inline-block; width: 0.42rem; height: 0.42rem;
  margin-right: 0.22rem; border-radius: 50%;
  background: currentColor; opacity: 0.75; vertical-align: 0.02em;
}
.nav-count {
  flex: none; align-self: flex-start; margin-top: 0.16rem;
  padding: 0.05rem 0.35rem;
  border: 1px solid var(--site-border); border-radius: 999px;
  background: var(--site-surface-2); color: var(--site-text-subtle);
  font-size: 0.6rem; font-weight: 650; font-variant-numeric: tabular-nums;
}
.nav-kind {
  flex: none; align-self: flex-start; margin-top: 0.18rem;
  font-size: 0.58rem; font-weight: 700; letter-spacing: 0.07em;
  text-transform: uppercase; color: var(--site-text-muted); opacity: 0.75;
}
.nav-group-label {
  display: flex; align-items: center; gap: 0.35rem;
  margin: 0.55rem 0.45rem 0.18rem; padding-top: 0.45rem;
  border-top: 1px dashed var(--site-border);
  font-size: 0.62rem; font-weight: 700; letter-spacing: 0.09em;
  text-transform: uppercase; color: var(--site-text-muted);
}
.nav-children > .nav-group-label:first-child {
  margin-top: 0.15rem; padding-top: 0; border-top: 0;
}
.nav-group-count {
  margin-left: auto; font-size: 0.58rem; font-weight: 650;
  letter-spacing: 0; opacity: 0.7;
}
.nav-link[aria-current='page'] {
  background: var(--site-accent-soft);
  color: var(--site-accent);
  font-weight: 650;
}
.nav-link[aria-current='page'] .nav-link-text { font-weight: 650; }
.is-active-trail > .nav-row > .nav-link .nav-link-text {
  color: var(--site-accent);
  font-weight: 600;
}
.nav-children {
  list-style: none; margin: 0.05rem 0 0.15rem 0;
  padding: 0 0 0 0.55rem;
  border-left: 1px solid var(--site-border);
}
.nav-item[data-depth='0'] > .nav-children { margin-left: 0.65rem; }
</style>
