<template>
  <div ref="root" class="theme-control">
    <button
      ref="trigger"
      type="button"
      class="icon-button theme-trigger"
      :aria-label="`Color theme: ${currentLabel}`"
      aria-haspopup="menu"
      :aria-expanded="open"
      data-theme-trigger
      @click="toggle"
      @keydown.down.prevent="openMenu(true)"
    >
      <svg v-if="isDarkIcon" class="icon" viewBox="0 0 24 24" aria-hidden="true">
        <path d="M20.5 14.5A8.5 8.5 0 0 1 9.5 3.5 8.5 8.5 0 1 0 20.5 14.5Z" />
      </svg>
      <svg v-else class="icon" viewBox="0 0 24 24" aria-hidden="true">
        <circle cx="12" cy="12" r="4" />
        <path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4" />
      </svg>
      <span class="sr-only">{{ currentLabel }}</span>
    </button>

    <ul
      v-if="open"
      ref="menu"
      class="theme-menu"
      role="menu"
      aria-label="Color theme"
      @keydown.escape.prevent.stop="close(true)"
      @keydown.down.prevent="move(1)"
      @keydown.up.prevent="move(-1)"
      @keydown.home.prevent="focusOption(0)"
      @keydown.end.prevent="focusOption(options.length - 1)"
    >
      <li v-for="(option, index) in options" :key="option.value" role="none">
        <button
          :ref="(el) => setOptionRef(el, index)"
          type="button"
          role="menuitemradio"
          :aria-checked="theme.mode === option.value"
          class="theme-option"
          :class="{ 'is-active': theme.mode === option.value }"
          :data-theme-option="option.value"
          @click="select(option.value)"
        >
          <span class="theme-option-check" aria-hidden="true">
            <svg v-if="theme.mode === option.value" viewBox="0 0 24 24"><path d="M5 12l5 5L20 7" /></svg>
          </span>
          {{ option.label }}
        </button>
      </li>
    </ul>
  </div>
</template>

<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, ref, type ComponentPublicInstance } from 'vue'
import { themeModeLabel, useThemeStore, type ThemeMode } from '../stores/themeStore'

const theme = useThemeStore()
const root = ref<HTMLElement | null>(null)
const trigger = ref<HTMLButtonElement | null>(null)
const menu = ref<HTMLElement | null>(null)
const open = ref(false)
const optionRefs = ref<HTMLButtonElement[]>([])

const isDarkIcon = computed(
  () => ['dark', 'oled', 'night'].includes(theme.resolved),
)

const options = computed<Array<{ value: ThemeMode; label: string }>>(() =>
  theme.modes.map((value) => ({ value, label: themeModeLabel(value) })),
)

const currentLabel = computed(
  () => themeModeLabel(theme.mode),
)

function setOptionRef(el: Element | ComponentPublicInstance | null, index: number): void {
  if (el instanceof HTMLButtonElement) optionRefs.value[index] = el
}

async function openMenu(focusSelected = false): Promise<void> {
  open.value = true
  await nextTick()
  if (focusSelected) {
    const selectedIndex = options.value.findIndex((option) => option.value === theme.mode)
    focusOption(selectedIndex >= 0 ? selectedIndex : 0)
  }
}

function close(returnFocus = false): void {
  open.value = false
  if (returnFocus) trigger.value?.focus()
}

function toggle(): void {
  if (open.value) close()
  else void openMenu()
}

function focusOption(index: number): void {
  const refs = optionRefs.value.filter(Boolean)
  if (refs.length === 0) return
  const target = refs[Math.max(0, Math.min(index, refs.length - 1))]
  target?.focus()
}

function move(delta: number): void {
  const buttons = optionRefs.value.filter(Boolean)
  if (buttons.length === 0) return
  const currentIndex = buttons.indexOf(document.activeElement as HTMLButtonElement)
  const nextIndex = (currentIndex + delta + buttons.length) % buttons.length
  buttons[nextIndex]?.focus()
}

function select(value: ThemeMode): void {
  theme.setMode(value)
  close(true)
}

function onDocumentPointerDown(event: PointerEvent): void {
  if (!open.value) return
  const target = event.target as Node | null
  if (root.value && target && !root.value.contains(target)) close()
}

function onDocumentKeydown(event: KeyboardEvent): void {
  if (open.value && event.key === 'Escape') close(true)
}

onMounted(() => {
  document.addEventListener('pointerdown', onDocumentPointerDown)
  document.addEventListener('keydown', onDocumentKeydown)
})

onBeforeUnmount(() => {
  document.removeEventListener('pointerdown', onDocumentPointerDown)
  document.removeEventListener('keydown', onDocumentKeydown)
})
</script>

<style scoped>
.theme-control { position: relative; display: inline-flex; }
.icon-button {
  display: inline-flex; align-items: center; justify-content: center;
  width: 36px; height: 36px; border-radius: 10px; border: 1px solid transparent;
  background: transparent; color: var(--site-topbar-muted, var(--site-text-muted)); cursor: pointer;
  transition: background-color 0.15s ease, color 0.15s ease;
}
.icon-button:hover { background: var(--site-topbar-hover, var(--site-surface-2)); color: var(--site-topbar-text, var(--site-text)); }
.icon-button:focus-visible { outline: 2px solid var(--site-topbar-focus, var(--site-accent)); outline-offset: 2px; }
.icon { width: 18px; height: 18px; fill: none; stroke: currentColor; stroke-width: 1.75; stroke-linecap: round; stroke-linejoin: round; }
.theme-menu {
  position: absolute; right: 0; top: calc(100% + 8px); z-index: 60;
  min-width: 9rem; margin: 0; padding: 0.35rem; list-style: none;
  background: var(--site-surface); color: var(--site-text);
  border: 1px solid var(--site-border); border-radius: 12px;
  box-shadow: var(--site-shadow-lg);
}
.theme-option {
  display: flex; align-items: center; gap: 0.55rem; width: 100%;
  padding: 0.5rem 0.65rem; border: 0; border-radius: 8px;
  background: transparent; color: inherit; font: inherit; font-size: 0.875rem;
  text-align: left; cursor: pointer;
}
.theme-option:hover, .theme-option:focus-visible { background: var(--site-surface-2); outline: none; }
.theme-option.is-active { color: var(--site-accent); font-weight: 600; }
.theme-option-check { display: inline-flex; width: 14px; height: 14px; }
.theme-option-check svg { width: 14px; height: 14px; fill: none; stroke: currentColor; stroke-width: 2.2; stroke-linecap: round; stroke-linejoin: round; }
</style>
