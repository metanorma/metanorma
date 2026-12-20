<template>
  <nav v-if="crumbs.length > 0" class="breadcrumbs" aria-label="Breadcrumb">
    <ol class="breadcrumb-list">
      <li v-for="(crumb, index) in crumbs" :key="crumb.id || `${index}-${crumb.title}`" class="breadcrumb-item">
        <a
          v-if="crumb.route && !isCurrentCrumb(crumb, index)"
          class="breadcrumb-link"
          :href="crumb.route"
        >
          {{ crumb.title }}
        </a>
        <span
          v-else
          class="breadcrumb-current"
          :aria-current="isLast(index) ? 'page' : undefined"
        >
          {{ crumb.title }}
        </span>
      </li>
    </ol>
  </nav>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import type { BreadcrumbItem } from '../types'
import { normalizeHrefPath } from '../utils/routing'

const props = defineProps<{
  items?: BreadcrumbItem[]
  currentPath?: string
}>()

function breadcrumbKey(crumb: BreadcrumbItem): string {
  return (crumb.title ?? '').trim().toLowerCase().replace(/\s+/g, ' ')
}

const crumbs = computed<BreadcrumbItem[]>(() => {
  const out: BreadcrumbItem[] = []
  for (const crumb of props.items ?? []) {
    const previous = out[out.length - 1]
    const key = breadcrumbKey(crumb)
    if (previous && key && breadcrumbKey(previous) === key) {
      if (crumb.route) out[out.length - 1] = crumb
      continue
    }
    out.push(crumb)
  }
  return out
})
const currentNormalized = computed(() => normalizeHrefPath(props.currentPath ?? ''))

function isLast(index: number): boolean {
  return index === crumbs.value.length - 1
}

function isCurrentCrumb(crumb: BreadcrumbItem, index: number): boolean {
  if (isLast(index)) return true
  if (!crumb.route) return false
  return normalizeHrefPath(crumb.route) === currentNormalized.value
}
</script>

<style scoped>
.breadcrumbs { margin-bottom: 1.4rem; }
.breadcrumb-list {
  display: flex; flex-wrap: wrap; align-items: center; gap: 0.15rem;
  list-style: none; margin: 0; padding: 0;
  font-size: 0.8rem; color: var(--site-text-muted);
}
.breadcrumb-item { display: inline-flex; align-items: center; min-width: 0; }
.breadcrumb-item + .breadcrumb-item::before {
  content: '/'; margin: 0 0.45rem; color: var(--site-border-strong);
}
.breadcrumb-link {
  color: var(--site-text-muted); text-decoration: none;
  border-radius: 4px; overflow-wrap: anywhere;
}
.breadcrumb-link:hover { color: var(--site-accent); text-decoration: underline; }
.breadcrumb-link:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 2px; }
.breadcrumb-current { color: var(--site-text); font-weight: 550; overflow-wrap: anywhere; }
</style>
