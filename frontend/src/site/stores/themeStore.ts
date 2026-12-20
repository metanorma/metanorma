import { defineStore } from 'pinia'
import { computed, ref } from 'vue'
import type { ThemeProfileRef } from '../types'

export type ThemeMode = 'light' | 'dark' | 'system'
export type ResolvedTheme = 'light' | 'dark'

export const THEME_STORAGE_KEY = 'metanorma-site-theme'

const THEME_MODES: ThemeMode[] = ['light', 'dark', 'system']

function readStoredMode(): ThemeMode | null {
  if (typeof window === 'undefined') return null
  try {
    const stored = window.localStorage.getItem(THEME_STORAGE_KEY)
    if (stored === 'light' || stored === 'dark' || stored === 'system') return stored
  } catch {
    // Storage can be unavailable in private or embedded contexts.
  }
  return null
}

function systemPrefersDark(): boolean {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') {
    return false
  }
  try {
    return window.matchMedia('(prefers-color-scheme: dark)').matches
  } catch {
    return false
  }
}

function applyThemeAttribute(mode: ThemeMode, resolved: ResolvedTheme, profileName?: string): void {
  if (typeof document === 'undefined') return
  const root = document.documentElement
  root.setAttribute('data-theme', resolved)
  root.setAttribute('data-theme-mode', mode)
  root.style.colorScheme = resolved
  if (profileName) root.setAttribute('data-theme-profile', profileName)
}

export const useThemeStore = defineStore('site-theme', () => {
  const mode = ref<ThemeMode>(readStoredMode() ?? 'system')
  const systemDark = ref<boolean>(systemPrefersDark())
  const profile = ref<ThemeProfileRef | null>(null)
  let mediaQuery: MediaQueryList | null = null
  let mediaListener: ((event: MediaQueryListEvent) => void) | null = null

  const resolved = computed<ResolvedTheme>(() => {
    if (mode.value === 'system') return systemDark.value ? 'dark' : 'light'
    return mode.value
  })

  function apply(): void {
    applyThemeAttribute(mode.value, resolved.value, profile.value?.name)
  }

  function setMode(next: ThemeMode): void {
    if (!THEME_MODES.includes(next)) return
    mode.value = next
    try {
      if (typeof window !== 'undefined') {
        window.localStorage.setItem(THEME_STORAGE_KEY, next)
      }
    } catch {
      // Storage is optional.
    }
    apply()
  }

  function cycleMode(): void {
    const index = THEME_MODES.indexOf(mode.value)
    setMode(THEME_MODES[(index + 1) % THEME_MODES.length])
  }

  function setProfile(next: ThemeProfileRef | null | undefined): void {
    profile.value = next ?? null
    apply()
  }

  function refreshSystemPreference(): void {
    systemDark.value = systemPrefersDark()
    apply()
  }

  function startListening(): void {
    if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') return
    if (mediaQuery && mediaListener) {
      mediaQuery.removeEventListener('change', mediaListener)
    }
    try {
      mediaQuery = window.matchMedia('(prefers-color-scheme: dark)')
    } catch {
      return
    }
    systemDark.value = mediaQuery.matches
    mediaListener = (event: MediaQueryListEvent) => {
      systemDark.value = event.matches
      apply()
    }
    mediaQuery.addEventListener('change', mediaListener)
    apply()
  }

  function stopListening(): void {
    if (mediaQuery && mediaListener) {
      mediaQuery.removeEventListener('change', mediaListener)
    }
    mediaQuery = null
    mediaListener = null
  }

  apply()

  return {
    mode,
    resolved,
    profile,
    setMode,
    cycleMode,
    setProfile,
    apply,
    refreshSystemPreference,
    startListening,
    stopListening,
  }
})
