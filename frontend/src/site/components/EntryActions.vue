<template>
  <div ref="root" class="entry-actions" role="toolbar" aria-label="Page actions">
    <button
      type="button"
      class="entry-action"
      data-copy-link
      :aria-label="copied ? 'Link copied' : 'Copy link to this page'"
      @click="copyLink"
    >
      <svg class="action-icon" viewBox="0 0 24 24" aria-hidden="true">
        <path d="M10 13a5 5 0 0 0 7.1 0l2.4-2.4a5 5 0 0 0-7.1-7.1L11 4.9" />
        <path d="M14 11a5 5 0 0 0-7.1 0l-2.4 2.4a5 5 0 0 0 7.1 7.1L13 19.1" />
      </svg>
      <span class="entry-action-label">{{ copied ? 'Link copied' : 'Copy link' }}</span>
    </button>

    <button
      type="button"
      class="entry-action"
      data-print-page
      aria-label="Print this page"
      @click="printPage"
    >
      <svg class="action-icon" viewBox="0 0 24 24" aria-hidden="true">
        <path d="M6 9V3h12v6" />
        <path d="M6 18H4a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2" />
        <path d="M6 14h12v7H6z" />
      </svg>
      <span class="entry-action-label">Print</span>
    </button>

    <div class="reader-control">
      <button
        type="button"
        class="entry-action"
        data-reader-trigger
        aria-haspopup="true"
        :aria-expanded="open"
        aria-label="Reader settings"
        @click="toggle"
      >
        <span class="action-icon action-icon-text" aria-hidden="true">Aa</span>
        <span class="entry-action-label">Reader</span>
      </button>

      <div
        v-if="open"
        class="reader-menu"
        role="group"
        aria-label="Reader settings"
      >
        <div class="reader-row">
          <span class="reader-label">Text size</span>
          <div class="reader-stepper">
            <button
              type="button"
              class="reader-step"
              data-reader-font-decrease
              aria-label="Decrease text size"
              @click="reader.decreaseFont()"
            >−</button>
            <span class="reader-value" aria-live="polite">{{ fontPercent }}%</span>
            <button
              type="button"
              class="reader-step"
              data-reader-font-increase
              aria-label="Increase text size"
              @click="reader.increaseFont()"
            >+</button>
          </div>
        </div>
        <div class="reader-row">
          <span class="reader-label">Width</span>
          <div class="reader-segment" role="group" aria-label="Content width">
            <button
              type="button"
              class="reader-segment-button"
              :class="{ 'is-active': reader.settings.width === 'standard' }"
              :aria-pressed="reader.settings.width === 'standard'"
              data-reader-width-standard
              @click="reader.setWidth('standard')"
            >Standard</button>
            <button
              type="button"
              class="reader-segment-button"
              :class="{ 'is-active': reader.settings.width === 'wide' }"
              :aria-pressed="reader.settings.width === 'wide'"
              data-reader-width-wide
              @click="reader.setWidth('wide')"
            >Wide</button>
          </div>
        </div>
        <label class="reader-toggle">
          <input
            type="checkbox"
            data-reader-focus-toggle
            :checked="reader.settings.focus"
            @change="onFocusChange"
          />
          <span>Focus mode</span>
        </label>
        <button type="button" class="reader-reset" data-reader-reset @click="reader.reset()">
          Reset reader settings
        </button>
      </div>
    </div>

    <span class="sr-only" role="status" aria-live="polite">{{ statusMessage }}</span>
  </div>
</template>

<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { useReaderStore } from '../stores/readerStore'

const reader = useReaderStore()
const root = ref<HTMLElement | null>(null)
const open = ref(false)
const copied = ref(false)
let copiedTimer: ReturnType<typeof setTimeout> | null = null

const fontPercent = computed(() => Math.round(reader.settings.fontScale * 100))
const statusMessage = computed(() => (copied.value ? 'Link copied to clipboard' : ''))

async function copyLink(): Promise<void> {
  const url = typeof window !== 'undefined' ? window.location.href : ''
  if (!url) return
  try {
    if (typeof navigator !== 'undefined' && navigator.clipboard?.writeText) {
      await navigator.clipboard.writeText(url)
    } else {
      fallbackCopy(url)
    }
  } catch {
    fallbackCopy(url)
  }
  copied.value = true
  if (copiedTimer) clearTimeout(copiedTimer)
  copiedTimer = setTimeout(() => { copied.value = false }, 1800)
}

function fallbackCopy(text: string): void {
  if (typeof document === 'undefined') return
  const area = document.createElement('textarea')
  area.value = text
  area.setAttribute('readonly', '')
  area.style.position = 'fixed'
  area.style.opacity = '0'
  document.body.appendChild(area)
  area.select()
  try {
    document.execCommand?.('copy')
  } catch {
    // Clipboard is unavailable; nothing more to do.
  }
  area.remove()
}

function printPage(): void {
  if (typeof window !== 'undefined' && typeof window.print === 'function') {
    window.print()
  }
}

function toggle(): void {
  open.value = !open.value
}

function onFocusChange(event: Event): void {
  reader.setFocus((event.target as HTMLInputElement).checked)
}

function onDocumentPointerDown(event: PointerEvent): void {
  if (!open.value) return
  const target = event.target as Node | null
  if (root.value && target && !root.value.contains(target)) open.value = false
}

function onDocumentKeydown(event: KeyboardEvent): void {
  if (open.value && event.key === 'Escape') open.value = false
}

onMounted(() => {
  reader.apply()
  document.addEventListener('pointerdown', onDocumentPointerDown)
  document.addEventListener('keydown', onDocumentKeydown)
})

onBeforeUnmount(() => {
  if (copiedTimer) clearTimeout(copiedTimer)
  document.removeEventListener('pointerdown', onDocumentPointerDown)
  document.removeEventListener('keydown', onDocumentKeydown)
})
</script>

<style scoped>
.entry-actions {
  display: flex; flex-wrap: wrap; align-items: center; gap: 0.4rem;
  margin: 0 0 1.25rem;
}
.entry-action {
  display: inline-flex; align-items: center; gap: 0.4rem;
  min-height: 34px; padding: 0.3rem 0.65rem;
  border: 1px solid var(--site-border); border-radius: 8px;
  background: var(--site-surface); color: var(--site-text-muted);
  font: inherit; font-size: 0.78rem; font-weight: 600; cursor: pointer;
  transition: border-color 0.15s ease, color 0.15s ease, background-color 0.15s ease;
}
.entry-action:hover { color: var(--site-text); border-color: var(--site-border-strong); background: var(--site-surface-2); }
.entry-action:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 2px; }
.action-icon { width: 15px; height: 15px; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; }
.action-icon-text { display: inline-flex; align-items: center; justify-content: center; font-size: 0.8rem; font-weight: 700; letter-spacing: -0.02em; }
.reader-control { position: relative; }
.reader-menu {
  position: absolute; right: 0; left: auto; top: calc(100% + 6px); z-index: 60;
  width: min(15rem, calc(100vw - 1.5rem)); padding: 0.75rem;
  background: var(--site-surface); color: var(--site-text);
  border: 1px solid var(--site-border); border-radius: 12px;
  box-shadow: var(--site-shadow-lg);
}
.reader-row { display: flex; align-items: center; justify-content: space-between; gap: 0.75rem; margin-bottom: 0.65rem; }
.reader-label { font-size: 0.74rem; font-weight: 700; text-transform: uppercase; letter-spacing: 0.05em; color: var(--site-text-muted); }
.reader-stepper { display: inline-flex; align-items: center; gap: 0.35rem; }
.reader-step {
  width: 28px; height: 28px; display: inline-flex; align-items: center; justify-content: center;
  border: 1px solid var(--site-border); border-radius: 7px; background: var(--site-surface-2);
  color: var(--site-text); font: inherit; font-size: 1rem; line-height: 1; cursor: pointer;
}
.reader-step:hover { border-color: var(--site-border-strong); }
.reader-value { min-width: 3rem; text-align: center; font-family: var(--site-font-mono); font-size: 0.76rem; }
.reader-segment { display: inline-flex; border: 1px solid var(--site-border); border-radius: 8px; overflow: hidden; }
.reader-segment-button {
  border: 0; background: transparent; color: var(--site-text-muted);
  padding: 0.3rem 0.55rem; font: inherit; font-size: 0.76rem; font-weight: 600; cursor: pointer;
}
.reader-segment-button.is-active { background: var(--site-accent); color: var(--site-on-accent); }
.reader-toggle { display: flex; align-items: center; gap: 0.5rem; font-size: 0.82rem; margin: 0.6rem 0; cursor: pointer; }
.reader-toggle input { width: 16px; height: 16px; accent-color: var(--site-accent); }
.reader-reset {
  width: 100%; padding: 0.35rem; border: 1px solid var(--site-border); border-radius: 8px;
  background: var(--site-surface-2); color: var(--site-text-muted); font: inherit; font-size: 0.76rem; cursor: pointer;
}
.reader-reset:hover { color: var(--site-text); border-color: var(--site-border-strong); }
@media (max-width: 1023px), (pointer: coarse) {
  .entry-action { min-height: 44px; padding: 0.4rem 0.75rem; }
  .reader-step { width: 44px; height: 44px; }
  .reader-segment-button { min-height: 44px; }
  .reader-reset { min-height: 44px; }
  .reader-toggle { min-height: 44px; }
}
</style>
