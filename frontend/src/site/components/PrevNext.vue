<template>
  <nav
    v-if="previous || next"
    class="prev-next"
    :class="{ 'only-next': !previous, 'only-prev': !next }"
    aria-label="Previous and next"
  >
    <a
      v-if="previous"
      class="prev-next-card prev-next-prev"
      rel="prev"
      :href="previous.path"
    >
      <span class="prev-next-direction">
        <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M19 12H5M11 18l-6-6 6-6" /></svg>
        {{ labels.previous }}
      </span>
      <span class="prev-next-title">{{ previous.title || previous.path }}</span>
    </a>
    <a
      v-if="next"
      class="prev-next-card prev-next-next"
      rel="next"
      :href="next.path"
    >
      <span class="prev-next-direction">
        {{ labels.next }}
        <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12h14M13 6l6 6-6 6" /></svg>
      </span>
      <span class="prev-next-title">{{ next.title || next.path }}</span>
    </a>
  </nav>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import type { BundleRoute } from '../types'
import { useThemeStore } from '../stores/themeStore'

defineProps<{
  previous?: BundleRoute | null
  next?: BundleRoute | null
}>()

const theme = useThemeStore()
const labels = computed(() => theme.branding.labels)
</script>

<style scoped>
.prev-next {
  display: grid; grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 0.85rem; margin-top: 3rem; padding-top: 1.25rem;
  border-top: 1px solid var(--site-border);
}
.prev-next-card {
  display: flex; flex-direction: column; gap: 0.3rem;
  padding: 0.9rem 1rem; border-radius: 12px;
  border: 1px solid var(--site-border); background: var(--site-surface);
  text-decoration: none; color: var(--site-text);
  transition: border-color 0.15s ease, background-color 0.15s ease;
}
.prev-next-card:hover { border-color: var(--site-accent); background: var(--site-surface-2); }
.prev-next-card:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 2px; }
.prev-next-next { text-align: right; align-items: flex-end; }
.prev-next.only-next .prev-next-next { grid-column: 2; }
.prev-next-direction {
  display: inline-flex; align-items: center; gap: 0.3rem;
  font-size: 0.72rem; font-weight: 600; text-transform: uppercase;
  letter-spacing: 0.07em; color: var(--site-text-muted);
}
.prev-next-direction svg {
  width: 13px; height: 13px; fill: none; stroke: currentColor;
  stroke-width: 2; stroke-linecap: round; stroke-linejoin: round;
}
.prev-next-title { font-size: 0.9rem; font-weight: 600; color: var(--site-text-heading); overflow-wrap: anywhere; }
@media (max-width: 640px) {
  .prev-next { grid-template-columns: 1fr; }
  .prev-next.only-next .prev-next-next { grid-column: auto; }
  .prev-next-next { text-align: left; align-items: flex-start; }
}
</style>
