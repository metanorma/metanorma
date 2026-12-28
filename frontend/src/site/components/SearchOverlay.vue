<template>
  <div class="search-overlay" @click.self="close" @keydown="onOverlayKeydown">
    <div
      class="search-dialog"
      role="dialog"
      aria-modal="true"
      :aria-label="`${labels.search} this site`"
    >
      <div class="search-input-row">
        <svg class="search-icon" viewBox="0 0 24 24" aria-hidden="true">
          <circle cx="11" cy="11" r="7" />
          <path d="M20 20l-3.2-3.2" />
        </svg>
        <input
          ref="inputEl"
          v-model="query"
          class="search-input"
          type="search"
          role="combobox"
          :aria-label="`${labels.search} this site`"
          aria-autocomplete="list"
          aria-expanded="true"
          :aria-controls="listboxId"
          :aria-activedescendant="activeOptionId"
          :placeholder="placeholder"
          autocomplete="off"
          autocapitalize="off"
          spellcheck="false"
          data-search-input
          @keydown="onInputKeydown"
        />
        <button
          type="button"
          class="search-close"
          aria-label="Close search"
          @click="close"
        >
          <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18" /></svg>
          <span class="search-close-label">Esc</span>
        </button>
      </div>

      <div class="search-body">
        <p class="search-summary" role="status" aria-live="polite">
          {{ summary }}
        </p>

        <ul
          v-if="results.length > 0"
          :id="listboxId"
          class="search-results"
          role="listbox"
          aria-label="Search results"
        >
          <li
            v-for="(result, index) in results"
            :id="`${listboxId}-option-${index}`"
            :key="result.document.id"
            class="search-result"
            :class="{ 'is-active': index === activeIndex }"
            role="option"
            :aria-selected="index === activeIndex ? 'true' : 'false'"
            @mouseenter="setActive(index)"
            @mousedown.prevent
            @click="select(result.document.route)"
          >
            <div class="search-result-head">
              <span class="search-result-title">
                <HighlightText :text="result.document.title || result.document.route || result.document.id" :tokens="tokens" />
              </span>
              <span v-if="result.document.kind" class="search-result-kind">{{ result.document.kind }}</span>
            </div>
            <p v-if="result.document.excerpt" class="search-result-excerpt">
              <HighlightText :text="result.document.excerpt" :tokens="tokens" />
            </p>
            <p v-else-if="result.document.headings && result.document.headings.length > 0" class="search-result-excerpt">
              <HighlightText :text="result.document.headings.join(' › ')" :tokens="tokens" />
            </p>
            <p class="search-result-route">{{ result.document.route }}</p>
          </li>
        </ul>

        <div v-else class="search-empty" role="status">
          <p class="search-empty-title">{{ emptyTitle }}</p>
          <p class="search-empty-hint">Try a different term or browse the navigation tree.</p>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { useSiteStore } from '../stores/siteStore'
import { useSiteUiStore } from '../stores/uiStore'
import { useThemeStore } from '../stores/themeStore'
import { searchDocuments, tokenizeQuery } from '../utils/search'
import HighlightText from './HighlightText.vue'

const site = useSiteStore()
const ui = useSiteUiStore()
const theme = useThemeStore()

const inputEl = ref<HTMLInputElement | null>(null)
const query = ref('')
const activeIndex = ref(0)
const listboxId = 'site-search-results'
let previousFocus: HTMLElement | null = null

const labels = computed(() => theme.branding.labels)
const placeholder = computed(() => theme.branding.searchPlaceholder)
const minQueryLength = computed(() => theme.branding.searchMinimumQueryLength)
const tokens = computed(() => tokenizeQuery(query.value))
const queryTooShort = computed(
  () => query.value.trim().length > 0 && query.value.trim().length < minQueryLength.value,
)
const results = computed(() =>
  queryTooShort.value ? [] : searchDocuments(site.searchDocuments, query.value, 40),
)

const summary = computed(() => {
  if (query.value.trim() === '') {
    return `Browse ${site.searchDocuments.length} pages`
  }
  if (queryTooShort.value) {
    return `Type at least ${minQueryLength.value} characters`
  }
  if (results.value.length === 0) return 'No matching pages'
  return `${results.value.length} ${results.value.length === 1 ? 'result' : 'results'}`
})
const emptyTitle = computed(() =>
  queryTooShort.value
    ? `Type at least ${minQueryLength.value} characters`
    : (theme.branding.labels.no_results || 'No results found'),
)

const activeOptionId = computed(() =>
  results.value.length > 0 ? `${listboxId}-option-${activeIndex.value}` : undefined,
)

watch(query, () => {
  activeIndex.value = 0
})

watch(activeIndex, async () => {
  await nextTick()
  const id = activeOptionId.value
  if (!id) return
  const el = document.getElementById(id)
  if (el && typeof el.scrollIntoView === 'function') {
    el.scrollIntoView({ block: 'nearest' })
  }
})

function setActive(index: number): void {
  activeIndex.value = index
}

function moveActive(delta: number): void {
  if (results.value.length === 0) return
  const next = (activeIndex.value + delta + results.value.length) % results.value.length
  activeIndex.value = next
}

function select(route: string | undefined): void {
  close()
  if (route) void site.navigate(route, { kind: 'push' })
}

function close(): void {
  ui.closeSearch()
}

function onInputKeydown(event: KeyboardEvent): void {
  if (event.key === 'ArrowDown') {
    event.preventDefault()
    moveActive(1)
  } else if (event.key === 'ArrowUp') {
    event.preventDefault()
    moveActive(-1)
  } else if (event.key === 'Enter') {
    event.preventDefault()
    const result = results.value[activeIndex.value]
    if (result) select(result.document.route)
  } else if (event.key === 'Escape') {
    event.preventDefault()
    event.stopPropagation()
    close()
  }
}

function onOverlayKeydown(event: KeyboardEvent): void {
  if (event.key === 'Escape') {
    event.preventDefault()
    event.stopPropagation()
    close()
    return
  }
  if (event.key !== 'Tab') return
  const dialog = event.currentTarget as HTMLElement | null
  if (!dialog) return
  const focusable = Array.from(
    dialog.querySelectorAll<HTMLElement>(
      'a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])',
    ),
  ).filter((el) => !el.hasAttribute('hidden') && el.offsetParent !== null)
  if (focusable.length === 0) return
  const first = focusable[0]
  const last = focusable[focusable.length - 1]
  if (event.shiftKey && document.activeElement === first) {
    event.preventDefault()
    last.focus()
  } else if (!event.shiftKey && document.activeElement === last) {
    event.preventDefault()
    first.focus()
  }
}

onMounted(async () => {
  previousFocus = document.activeElement instanceof HTMLElement ? document.activeElement : null
  document.body.classList.add('search-open')
  await nextTick()
  inputEl.value?.focus()
})

onBeforeUnmount(() => {
  document.body.classList.remove('search-open')
  if (previousFocus && document.contains(previousFocus)) {
    previousFocus.focus()
  }
})
</script>

<style scoped>
.search-overlay {
  position: fixed; inset: 0; z-index: 80;
  display: flex; align-items: flex-start; justify-content: center;
  padding: clamp(1rem, 6vh, 4rem) 1rem 1rem;
  background: var(--site-overlay-bg);
  backdrop-filter: blur(4px);
  overflow-y: auto;
}
.search-dialog {
  width: min(44rem, 100%);
  background: var(--site-surface);
  color: var(--site-text);
  border: 1px solid var(--site-border);
  border-radius: 16px;
  box-shadow: var(--site-shadow-xl);
  overflow: hidden;
}
.search-input-row {
  display: flex; align-items: center; gap: 0.65rem;
  padding: 0.8rem 0.9rem;
  border-bottom: 1px solid var(--site-border);
}
.search-icon {
  width: 20px; height: 20px; flex-shrink: 0;
  fill: none; stroke: var(--site-text-muted); stroke-width: 1.8;
  stroke-linecap: round; stroke-linejoin: round;
}
.search-input {
  flex: 1; min-width: 0; border: 0; background: transparent;
  color: var(--site-text); font: inherit; font-size: 1rem;
  outline: none; padding: 0.3rem 0;
}
.search-input::placeholder { color: var(--site-text-subtle); }
.search-input::-webkit-search-cancel-button { display: none; }
.search-close {
  display: inline-flex; align-items: center; gap: 0.35rem;
  border: 1px solid var(--site-border); border-radius: 7px;
  padding: 0.25rem 0.45rem; background: var(--site-surface-2);
  color: var(--site-text-muted); font: inherit; font-size: 0.7rem; cursor: pointer;
}
.search-close svg { width: 13px; height: 13px; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; }
.search-close:hover { color: var(--site-text); border-color: var(--site-border-strong); }
.search-close:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 2px; }
.search-body { max-height: min(60vh, 32rem); overflow-y: auto; padding: 0.65rem; }
.search-summary {
  margin: 0 0 0.5rem; padding: 0 0.35rem;
  font-size: 0.7rem; font-weight: 600; text-transform: uppercase;
  letter-spacing: 0.07em; color: var(--site-text-muted);
}
.search-results { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 0.15rem; }
.search-result {
  padding: 0.65rem 0.75rem; border-radius: 10px; cursor: pointer;
  border: 1px solid transparent;
}
.search-result.is-active { background: var(--site-surface-2); border-color: var(--site-border); }
.search-result-head { display: flex; align-items: baseline; justify-content: space-between; gap: 0.75rem; }
.search-result-title { font-size: 0.9rem; font-weight: 600; color: var(--site-text-heading); }
.search-result-kind {
  flex-shrink: 0; font-size: 0.62rem; text-transform: uppercase; letter-spacing: 0.05em;
  color: var(--site-accent); background: var(--site-accent-soft);
  padding: 0.1rem 0.4rem; border-radius: 999px;
}
.search-result-excerpt { margin: 0.3rem 0 0; font-size: 0.8rem; line-height: 1.5; color: var(--site-text-muted); }
.search-result-route {
  margin: 0.35rem 0 0; font-family: var(--site-font-mono);
  font-size: 0.68rem; color: var(--site-text-subtle);
  overflow: hidden; text-overflow: ellipsis; white-space: nowrap;
}
:deep(.search-match) {
  background: var(--site-mark-bg); color: var(--site-text-heading);
  border-radius: 3px; padding: 0 0.1em;
}
.search-empty { padding: 1.5rem 0.5rem; text-align: center; }
.search-empty-title { margin: 0 0 0.35rem; font-weight: 600; color: var(--site-text-heading); }
.search-empty-hint { margin: 0; font-size: 0.82rem; color: var(--site-text-muted); }
@media (max-width: 640px) {
  .search-overlay { padding: 0.5rem; }
  .search-close-label { display: none; }
  .search-body { max-height: calc(100vh - 7rem); }
}
</style>
