<template>
  <article
    class="site-entry"
    :id="anchor"
    :data-entry-id="entry.id"
    :data-entry-kind="entry.node_type || undefined"
  >
    <header v-if="showHeader" class="entry-header">
      <div v-if="showMeta" class="entry-meta">
        <span v-if="entry.node_type" class="entry-kind">{{ entry.node_type }}</span>
        <span v-if="showTitle && entry.numbering" class="entry-numbering">{{ entry.numbering }}</span>
      </div>
      <component :is="headingTag" v-if="showTitle" class="entry-title">
        {{ entry.title }}
      </component>
      <p v-if="entry.description" class="entry-description">{{ entry.description }}</p>
    </header>

    <div v-if="contentHtml" class="entry-content" v-html="contentHtml"></div>

    <nav v-if="routedLinks.length > 0" class="entry-links-wrap" aria-label="Related entries">
      <h2 class="entry-links-title">Related entries</h2>
      <ul class="entry-links">
        <li v-for="(link, index) in routedLinks" :key="`${link.type || 'link'}-${link.target || index}`">
          <a
            class="entry-link"
            :href="link.route"
            :data-link-type="link.type || undefined"
            :data-link-target="link.target || undefined"
          >
            <span class="entry-link-body">
              <span v-if="link.type" class="entry-link-type">{{ link.type }}</span>
              <span class="entry-link-title">{{ link.title || link.target || link.route }}</span>
            </span>
            <svg class="entry-link-arrow" viewBox="0 0 24 24" aria-hidden="true">
              <path d="M5 12h14M13 6l6 6-6 6" />
            </svg>
          </a>
        </li>
      </ul>
    </nav>
  </article>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import type { ChunkEntry } from '../types'

const props = defineProps<{
  entry: ChunkEntry
  headingTag: 'h1' | 'h2'
}>()

const anchor = computed(() => props.entry.anchor || props.entry.id || 'entry')
const contentHtml = computed(() => props.entry.content?.html ?? '')
const contentHasH1 = computed(() => /<h1(?:\s|>)/i.test(contentHtml.value))
const showTitle = computed(() => !contentHasH1.value && Boolean(props.entry.title))
const showHeader = computed(
  () => showTitle.value || Boolean(props.entry.description),
)
const showMeta = computed(() => Boolean(props.entry.node_type) || (showTitle.value && Boolean(props.entry.numbering)))
const routedLinks = computed(() =>
  (props.entry.links ?? []).filter((link) => Boolean(link.route)),
)
</script>

<style scoped>
.site-entry { scroll-margin-top: calc(var(--site-topbar-height) + 20px); }
.entry-header { margin-bottom: 1.5rem; }
.entry-meta {
  display: flex; align-items: center; gap: 0.55rem;
  margin-bottom: 0.45rem;
}
.entry-kind {
  font-size: 0.66rem; font-weight: 700; text-transform: uppercase;
  letter-spacing: 0.08em; color: var(--site-accent);
  background: var(--site-accent-soft); border-radius: 999px;
  padding: 0.16rem 0.5rem;
}
.entry-numbering {
  font-family: var(--site-font-mono); font-size: 0.72rem;
  color: var(--site-text-muted);
}
.entry-title {
  margin: 0 0 0.5rem; font-size: clamp(1.7rem, 1.5rem + 1vw, 2.2rem);
  line-height: 1.18; letter-spacing: -0.025em; color: var(--site-text-heading);
  font-weight: 750;
}
.entry-description {
  margin: 0; font-size: 1.05rem; line-height: 1.6;
  color: var(--site-text-muted); max-width: 62ch;
}
.entry-links-wrap { margin-top: 2.5rem; padding-top: 1.5rem; border-top: 1px solid var(--site-border); }
.entry-links-title {
  margin: 0 0 0.75rem; font-size: 0.72rem; font-weight: 700;
  text-transform: uppercase; letter-spacing: 0.09em; color: var(--site-text-muted);
}
.entry-links {
  display: grid; grid-template-columns: repeat(auto-fill, minmax(16rem, 1fr));
  gap: 0.65rem; list-style: none; margin: 0; padding: 0;
}
.entry-link {
  display: flex; align-items: center; justify-content: space-between; gap: 0.75rem;
  height: 100%; padding: 0.7rem 0.85rem;
  border: 1px solid var(--site-border); border-radius: 10px;
  background: var(--site-surface); text-decoration: none;
  color: var(--site-text);
  transition: border-color 0.15s ease, background-color 0.15s ease, transform 0.15s ease;
}
.entry-link:hover { border-color: var(--site-accent); background: var(--site-surface-2); transform: translateY(-1px); }
.entry-link:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 2px; }
.entry-link-body { display: flex; flex-direction: column; gap: 0.12rem; min-width: 0; }
.entry-link-type {
  font-size: 0.62rem; font-weight: 600; text-transform: uppercase;
  letter-spacing: 0.06em; color: var(--site-text-muted);
}
.entry-link-title { font-size: 0.85rem; font-weight: 550; overflow-wrap: anywhere; }
.entry-link-arrow {
  width: 15px; height: 15px; flex-shrink: 0;
  fill: none; stroke: var(--site-text-muted); stroke-width: 1.8;
  stroke-linecap: round; stroke-linejoin: round;
}
.entry-link:hover .entry-link-arrow { stroke: var(--site-accent); }
</style>
