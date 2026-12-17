<template>
  <aside v-if="ui.headings.length > 0" class="on-this-page" aria-label="On this page">
    <div class="on-this-page-inner">
      <p class="otp-title">On this page</p>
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
            @click.prevent="go(heading.id)"
          >
            {{ heading.text }}
          </a>
        </li>
      </ul>
    </div>
  </aside>
</template>

<script setup lang="ts">
import { useSiteUiStore } from '../stores/uiStore'

const ui = useSiteUiStore()

function go(id: string): void {
  const element = document.getElementById(id)
  if (!element) return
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
.otp-item.is-active .otp-link {
  color: var(--site-accent); border-left-color: var(--site-accent); font-weight: 600;
}
@media (min-width: 1280px) {
  .on-this-page { display: block; }
}
</style>
