import { defineStore } from 'pinia'
import { ref } from 'vue'

export type ReaderWidth = 'standard' | 'wide'

export interface ReaderSettings {
  fontScale: number
  width: ReaderWidth
  focus: boolean
}

export const READER_STORAGE_KEY = 'metanorma-reader-settings'
export const READER_FONT_STEPS = [0.9, 1, 1.1, 1.2, 1.3]

function defaults(): ReaderSettings {
  return { fontScale: 1, width: 'standard', focus: false }
}

function clampScale(value: number): number {
  if (!Number.isFinite(value)) return 1
  return Math.min(READER_FONT_STEPS[READER_FONT_STEPS.length - 1], Math.max(READER_FONT_STEPS[0], value))
}

function readSettings(): ReaderSettings {
  if (typeof window === 'undefined') return defaults()
  try {
    const raw = window.localStorage.getItem(READER_STORAGE_KEY)
    if (!raw) return defaults()
    const parsed = JSON.parse(raw) as Partial<ReaderSettings>
    return {
      fontScale: clampScale(Number(parsed.fontScale ?? 1)),
      width: parsed.width === 'wide' ? 'wide' : 'standard',
      focus: Boolean(parsed.focus),
    }
  } catch {
    return defaults()
  }
}

function applySettings(settings: ReaderSettings): void {
  if (typeof document === 'undefined') return
  const root = document.documentElement
  root.style.setProperty('--reader-font-scale', String(settings.fontScale))
  root.setAttribute('data-reader-width', settings.width)
  root.setAttribute('data-reader-focus', settings.focus ? 'true' : 'false')
}

export const useReaderStore = defineStore('site-reader', () => {
  const settings = ref<ReaderSettings>(readSettings())

  function apply(): void {
    applySettings(settings.value)
  }

  function persist(): void {
    apply()
    try {
      if (typeof window !== 'undefined') {
        window.localStorage.setItem(READER_STORAGE_KEY, JSON.stringify(settings.value))
      }
    } catch {
      // Storage is optional.
    }
  }

  function increaseFont(): void {
    const index = READER_FONT_STEPS.findIndex((step) => step >= settings.value.fontScale)
    const next = index < 0 ? READER_FONT_STEPS[READER_FONT_STEPS.length - 1]
      : READER_FONT_STEPS[Math.min(index + 1, READER_FONT_STEPS.length - 1)]
    settings.value = { ...settings.value, fontScale: next }
    persist()
  }

  function decreaseFont(): void {
    const current = settings.value.fontScale
    const lower = [...READER_FONT_STEPS].reverse().find((step) => step < current)
    settings.value = { ...settings.value, fontScale: lower ?? READER_FONT_STEPS[0] }
    persist()
  }

  function resetFont(): void {
    settings.value = { ...settings.value, fontScale: 1 }
    persist()
  }

  function setWidth(width: ReaderWidth): void {
    settings.value = { ...settings.value, width: width === 'wide' ? 'wide' : 'standard' }
    persist()
  }

  function setFocus(focus: boolean): void {
    settings.value = { ...settings.value, focus: Boolean(focus) }
    persist()
  }

  function toggleFocus(): void {
    setFocus(!settings.value.focus)
  }

  function reset(): void {
    settings.value = defaults()
    persist()
  }

  apply()

  return {
    settings,
    apply,
    increaseFont,
    decreaseFont,
    resetFont,
    setWidth,
    setFocus,
    toggleFocus,
    reset,
  }
})
