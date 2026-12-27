<template>
  <details
    v-if="variant === 'inline' && ui.headings.length > 0"
    class="on-this-page-inline"
  >
    <summary class="otp-inline-summary">
      <span class="otp-title">{{ label }}</span>
      <span class="otp-inline-count">{{ ui.headings.length }}</span>
    </summary>
    <ul class="otp-list" role="list">
      <li
        v-for="heading in ui.headings"
        :key="heading.id"
        class="otp-item"
        :class="[`otp-level-${heading.level}`, { 'is-active': ui.activeHeadingId === heading.id }]"
      >
        <a
          class="otp-link"
          :href="`#${heading.id}`"
          :aria-current="ui.activeHeadingId === heading.id ? 'location' : undefined"
          @click.prevent="go(heading.id, $event)"
        >
          {{ heading.text }}
        </a>
      </li>
    </ul>
  </details>

  <aside
    v-else-if="variant !== 'inline' && ui.headings.length > 0"
    class="on-this-page"
    :aria-label="label"
  >
    <div class="on-this-page-inner">
      <p class="otp-title">{{ label }}</p>
      <ul class="otp-list" role="list">
        <li
          v-for="heading in ui.headings"
          :key="heading.id"
          class="otp-item"
          :class="[`otp-level-${heading.level}`, { 'is-active': ui.activeHeadingId === heading.id }]"
        >
          <a
            class="otp-link"
            :href="`#${heading.id}`"
            :aria-current="ui.activeHeadingId === heading.id ? 'location' : undefined"
            @click.prevent="go(heading.id, $event)"
          >
            {{ heading.text }}
          </a>
        </li>
      </ul>
    </div>
  </aside>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import { useSiteUiStore } from '../stores/uiStore'
import { useThemeStore } from '../stores/themeStore'

withDefaults(
  defineProps<{
    variant?: 'rail' | 'inline'
  }>(),
  { variant: 'rail' },
)

const ui = useSiteUiStore()
const theme = useThemeStore()

const label = computed(() => theme.branding.labels.on_this_page || 'On this page')

function go(id: string, event?: Event): void {
  const element = document.getElementById(id)
  if (!element) return
  const details = event?.currentTarget instanceof Element
    ? event.currentTarget.closest('details')
    : null
  if (details) details.open = false
  const reduceMotion = typeof window.matchMedia === 'function' &&
    window.matchMedia('(prefers-reduced-motion: reduce)').matches
  element.scrollIntoView({
    behavior: reduceMotion ? 'auto' : 'smooth',
    block: 'start',
  })
  ui.setActiveHeading(id)
  const target = `${window.location.pathname}${window.location.search}#${id}`
  window.history.pushState({ metanorma: true }, '', target)
}
</script>

<style scoped>
.on-this-page {
  position: sticky; top: var(--site-topbar-height);
  height: calc(100vh - var(--site-topbar-height));
  overflow-y: auto; padding: 2rem 1rem 2rem 0.5rem;
  display: none;
}
.on-this-page-inner { border-left: 1px solid var(--site-border); padding-left: 1rem; }
.otp-title {
  margin: 0 0 0.65rem; font-size: 0.68rem; font-weight: 700;
  text-transform: uppercase; letter-spacing: 0.09em; color: var(--site-text-muted);
}
.otp-list { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 0.1rem; }
.otp-link {
  display: block; padding: 0.25rem 0.35rem 0.25rem 0.55rem;
  border-left: 2px solid transparent; margin-left: -1.1rem;
  font-size: 0.78rem; line-height: 1.4; color: var(--site-text-muted);
  text-decoration: none; border-radius: 0 5px 5px 0;
}
.otp-link:hover { color: var(--site-text); }
.otp-link:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 1px; }
.otp-level-3 .otp-link { padding-left: 1.25rem; font-size: 0.75rem; }
.otp-level-4 .otp-link { padding-left: 2rem; font-size: 0.72rem; }
.otp-item.is-active .otp-link {
  color: var(--site-accent); border-left-color: var(--site-accent); font-weight: 600;
}
.on-this-page-inline {
  margin: 0 0 1.25rem;
  border: 1px solid var(--site-border);
  border-radius: 10px;
  background: var(--site-surface);
}
.otp-inline-summary {
  display: flex; align-items: center; justify-content: space-between;
  gap: 0.75rem; padding: 0.65rem 0.85rem; cursor: pointer;
  list-style: none; color: var(--site-text);
}
.otp-inline-summary::-webkit-details-marker { display: none; }
.otp-inline-summary::after {
  content: "▸"; flex: none; color: var(--site-accent); font-size: 0.85rem;
  transition: transform 0.15s ease;
}
.on-this-page-inline[open] .otp-inline-summary::after { transform: rotate(90deg); }
.otp-inline-summary .otp-title { margin: 0; }
.otp-inline-count {
  margin-left: auto; padding: 0.05rem 0.4rem; border-radius: 999px;
  background: var(--site-surface-2); color: var(--site-text-muted);
  font-size: 0.65rem; font-weight: 600; font-variant-numeric: tabular-nums;
}
.on-this-page-inline .otp-list {
  padding: 0 0.85rem 0.75rem;
  border-top: 1px solid var(--site-border);
  padding-top: 0.5rem;
}
.on-this-page-inline .otp-link { margin-left: 0; padding-left: 0.6rem; }
@media (min-width: 1200px) {
  .on-this-page { display: block; }
  .on-this-page-inline { display: none; }
}
</style>
