import { defineStore } from 'pinia'
import { computed, ref, shallowRef } from 'vue'
import type { SiteBundle, ThemeProfileRef } from '../types'
import {
  brandVariables,
  ensureFontLink,
  injectProfileStyle,
  modeVariables,
  resolveBranding,
  type Branding,
  type CssVariables,
} from '../utils/profile'

export type ThemeMode = string
export type ResolvedTheme = string

export interface ThemeConfig {
  modes?: string[]
  defaultMode?: string
}

export const THEME_STORAGE_KEY = 'metanorma-site-theme'
export const DEFAULT_THEME_MODES: ThemeMode[] = ['light', 'dark', 'system']
export const PROFILE_STYLE_ID = 'site-profile'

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

function isDark(resolved: ResolvedTheme): boolean {
  return resolved === 'dark' || resolved === 'oled' || resolved === 'night'
}

function applyAttributes(mode: ThemeMode, resolved: ResolvedTheme, profileName: string): void {
  if (typeof document === 'undefined') return
  const root = document.documentElement
  root.setAttribute('data-theme', resolved)
  root.setAttribute('data-theme-mode', mode)
  root.style.colorScheme = isDark(resolved) ? 'dark' : 'light'
  if (profileName) root.setAttribute('data-theme-profile', profileName)
  else root.removeAttribute('data-theme-profile')
}

const EMPTY_BRANDING: Branding = resolveBranding(null)

export const useThemeStore = defineStore('site-theme', () => {
  const storedMode = readStoredMode()
  const modes = ref<ThemeMode[]>([...DEFAULT_THEME_MODES])
  const mode = ref<ThemeMode>(
    storedMode && modes.value.includes(storedMode) ? storedMode : 'system',
  )
  const systemDark = ref<boolean>(systemPrefersDark())
  const profile = ref<ThemeProfileRef | null>(null)
  const branding = shallowRef<Branding>(EMPTY_BRANDING)
  let bundleValue: SiteBundle | null = null
  let appliedKeys = new Set<string>()
  let mediaQuery: MediaQueryList | null = null
  let mediaListener: ((event: MediaQueryListEvent) => void) | null = null

  const resolved = computed<ResolvedTheme>(() => {
    if (mode.value === 'system') return systemDark.value ? 'dark' : 'light'
    return mode.value
  })

  function clearAppliedVariables(): void {
    if (typeof document === 'undefined') return
    for (const key of appliedKeys) {
      document.documentElement.style.removeProperty(key)
    }
    appliedKeys = new Set<string>()
  }

  function applyVariables(variables: CssVariables): void {
    if (typeof document === 'undefined') return
    const target = document.documentElement.style
    for (const [key, value] of Object.entries(variables)) {
      target.setProperty(key, value)
      appliedKeys.add(key)
    }
  }

  function apply(): void {
    applyAttributes(mode.value, resolved.value, profile.value?.name ?? branding.value.profileName)
    // Brand and mode variables are set inline on <html> so a profile brands
    // the site even when no theme.css was emitted.
    if (branding.value.customized) {
      clearAppliedVariables()
      applyVariables(brandVariables(branding.value, bundleValue))
      applyVariables(modeVariables(branding.value, resolved.value))
    }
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

  /**
   * Apply the site profile (brand, palette, typography, modes) published in
   * the bundle. Safe to call on every bundle load; ids make the injected
   * style and font links idempotent.
   */
  function setBundle(bundle: SiteBundle | null | undefined): void {
    bundleValue = bundle ?? null
    branding.value = resolveBranding(bundleValue)
    if (typeof document !== 'undefined') {
      injectProfileStyle(PROFILE_STYLE_ID, branding.value, bundleValue)
      const base = String(bundleValue?.metadata?.base_path ?? '').trim()
      const prefix = base === '' || base === '/' ? '' : `/${base.replace(/^\/+|\/+$/g, '')}`
      ensureFontLink(branding.value.fontUrl)
      if (branding.value.stylesheet) {
        const href = branding.value.stylesheet.startsWith('/') || /^https?:\/\//i.test(branding.value.stylesheet)
          ? branding.value.stylesheet
          : `${prefix}/${branding.value.stylesheet.replace(/^\.?\//, '')}`
        ensureFontLink(href)
      }
      document.documentElement.setAttribute('data-site-profile', branding.value.profileName || 'default')
      document.documentElement.setAttribute(
        'data-reduced-motion',
        branding.value.reducedMotion ? 'true' : 'false',
      )
    }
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
    branding,
    configure,
    setMode,
    cycleMode,
    setProfile,
    setBundle,
    apply,
    clearAppliedVariables,
    refreshSystemPreference,
    startListening,
    stopListening,
  }
})
