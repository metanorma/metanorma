import { defineStore } from 'pinia'
import { computed, ref } from 'vue'
import type { ThemeProfileRef } from '../types'

export type ThemeMode = string
export type ResolvedTheme = string

export interface ThemeConfig {
  modes?: string[]
  defaultMode?: string
}

export const THEME_STORAGE_KEY = 'metanorma-site-theme'
export const DEFAULT_THEME_MODES: ThemeMode[] = ['light', 'dark', 'system']

const THEME_LABELS: Record<string, string> = {
  light: 'Light',
  sepia: 'Sepia',
  dark: 'Dark',
  oled: 'OLED',
  system: 'System',
}

export function themeModeLabel(mode: string): string {
  return THEME_LABELS[mode] ?? mode.charAt(0).toUpperCase() + mode.slice(1)
}

function normalizeModes(modes: string[] | undefined): ThemeMode[] {
  const seen = new Set<string>()
  const result: ThemeMode[] = []
  for (const raw of modes ?? []) {
    const value = String(raw ?? '').trim()
    if (!value || seen.has(value)) continue
    seen.add(value)
    result.push(value)
  }
  if (result.length === 0) return [...DEFAULT_THEME_MODES]
  if (!seen.has('system')) result.push('system')
  return result
}

function readStoredMode(): ThemeMode | null {
  if (typeof window === 'undefined') return null
  try {
    const stored = window.localStorage.getItem(THEME_STORAGE_KEY)
    if (stored && stored.trim()) return stored.trim()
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
  root.style.colorScheme = darkResolved(resolved) ? 'dark' : 'light'
  if (profileName) root.setAttribute('data-theme-profile', profileName)
}

function darkResolved(resolved: ThemeMode): boolean {
  return resolved === 'dark' || resolved === 'oled' || resolved === 'night'
}

export const useThemeStore = defineStore('site-theme', () => {
  const storedMode = readStoredMode()
  const modes = ref<ThemeMode[]>([...DEFAULT_THEME_MODES])
  const mode = ref<ThemeMode>(
    storedMode && modes.value.includes(storedMode) ? storedMode : 'system',
  )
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

  function configure(config: ThemeConfig = {}): void {
    const nextModes = normalizeModes(config.modes)
    modes.value = nextModes
    const stored = readStoredMode()
    if (stored && nextModes.includes(stored)) {
      mode.value = stored
    } else if (config.defaultMode && nextModes.includes(config.defaultMode)) {
      mode.value = config.defaultMode
    } else if (!nextModes.includes(mode.value)) {
      mode.value = nextModes.includes('system') ? 'system' : nextModes[0]
    }
    apply()
  }

  function setMode(next: ThemeMode): void {
    if (!modes.value.includes(next)) return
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
    const index = modes.value.indexOf(mode.value)
    setMode(modes.value[(index + 1) % modes.value.length])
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
    modes,
    resolved,
    profile,
    configure,
    setMode,
    cycleMode,
    setProfile,
    apply,
    refreshSystemPreference,
    startListening,
    stopListening,
  }
})
