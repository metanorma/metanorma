<template>
  <div class="route-state route-not-found">
    <p class="state-eyebrow">404</p>
    <h1 class="state-title">{{ labels.not_found }}</h1>
    <p class="state-message">
      We could not find a page at
      <code class="state-path">{{ displayPath }}</code>.
      It may have moved, or the link may be out of date.
    </p>
    <div class="state-actions">
      <a class="state-button state-button-primary" :href="site.startRoute || '/'">
        Go to {{ labels.home.toLowerCase() }}
      </a>
      <button v-if="branding.searchEnabled" type="button" class="state-button" @click="ui.openSearch()">
        {{ labels.search }} the site
      </button>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import { useSiteStore } from '../stores/siteStore'
import { useSiteUiStore } from '../stores/uiStore'
import { useThemeStore } from '../stores/themeStore'

const props = defineProps<{
  path?: string
}>()

const site = useSiteStore()
const ui = useSiteUiStore()
const theme = useThemeStore()
const labels = computed(() => theme.branding.labels)
const branding = computed(() => theme.branding)

const displayPath = computed(() => props.path || site.currentPath || '/')
</script>

<style scoped>
.route-state { max-width: 40rem; }
.state-eyebrow {
  margin: 0 0 0.4rem; font-size: 0.78rem; font-weight: 700;
  letter-spacing: 0.12em; color: var(--site-accent);
}
.state-title {
  margin: 0 0 0.6rem; font-size: 2rem; line-height: 1.15;
  letter-spacing: -0.025em; color: var(--site-text-heading);
}
.state-message { margin: 0 0 1.4rem; color: var(--site-text-muted); line-height: 1.65; }
.state-path {
  font-family: var(--site-font-mono); font-size: 0.85em;
  background: var(--site-surface-2); border: 1px solid var(--site-border);
  border-radius: 5px; padding: 0.08rem 0.35rem; color: var(--site-text);
  overflow-wrap: anywhere;
}
.state-actions { display: flex; flex-wrap: wrap; gap: 0.65rem; }
.state-button {
  display: inline-flex; align-items: center; justify-content: center;
  padding: 0.55rem 1rem; border-radius: 9px;
  border: 1px solid var(--site-border); background: var(--site-surface);
  color: var(--site-text); text-decoration: none;
  font: inherit; font-size: 0.85rem; font-weight: 600; cursor: pointer;
}
.state-button:hover { border-color: var(--site-accent); background: var(--site-surface-2); }
.state-button:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 2px; }
.state-button-primary {
  border-color: transparent; background: var(--site-accent); color: var(--site-on-accent);
}
.state-button-primary:hover { background: var(--site-accent); border-color: transparent; filter: brightness(1.05); }
</style>
