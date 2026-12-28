// Site profile branding: resolves the `site_profile` (plus the derived
// `theme_tokens`) published in site-bundle.json into brand values and CSS
// custom properties. Sites without a profile fall back to the runtime's
// built-in palette, so a profile can be added later with no frontend change.

import type {
  BundleRoute,
  NavigationEntry,
  SiteBundle,
  SiteProfile,
  SiteProfilePalette,
  ThemeTokens,
} from '../types'
import { normalizeHrefPath } from './routing'

export type CssVariables = Record<string, string>

export interface Branding {
  /** Profile id or theme name; set as data-theme-profile. */
  profileName: string
  /** Brand display name (brand.name, then site_name, then title). */
  name: string
  /** Tagline shown under the brand name. */
  tagline: string
  title: string
  description: string
  publisher: string
  url: string
  homeLabel: string
  /** Resolved logo href (site asset or absolute URL); empty when none. */
  logoSrc: string
  logoAlt: string
  palette: SiteProfilePalette
  fontBody: string
  fontSans: string
  fontMono: string
  fontUrl: string
  modes: string[]
  defaultMode: string
  stylesheet: string
  searchEnabled: boolean
  searchPlaceholder: string
  searchMinimumQueryLength: number
  labels: Required<Pick<Labels, keyof Labels>>
  reducedMotion: boolean
  /** True when the profile contributed any palette or font value. */
  customized: boolean
}

export interface Labels {
  home: string
  documents: string
  all_documents: string
  contents: string
  on_this_page: string
  previous: string
  next: string
  search: string
  no_results: string
  skip_to_content: string
  not_found: string
}

export const DEFAULT_LABELS: Labels = {
  home: 'Home',
  documents: '',
  all_documents: '',
  contents: 'Contents',
  on_this_page: 'On this page',
  previous: 'Previous',
  next: 'Next',
  search: 'Search',
  no_results: 'No results found',
  skip_to_content: 'Skip to main content',
  not_found: 'Page not found',
}

export const DEFAULT_MODES = ['light', 'dark', 'system']

export const THEME_STORAGE_KEY = 'metanorma-site-theme'

function text(value: unknown): string {
  return String(value ?? '').trim()
}

function nonEmpty(value: unknown): string | undefined {
  const result = text(value)
  return result === '' ? undefined : result
}

function paletteOf(profile: SiteProfile | undefined, tokens?: ThemeTokens): SiteProfilePalette {
  const palette = tokens?.palette ?? profile?.palette ?? {}
  const merged: SiteProfilePalette = { ...palette }
  const variables = tokens?.css_variables ?? {}
  // Theme tokens published by older serializers carry the palette only as
  // generated CSS variables; read those back so the brand still applies.
  const fromVariables: Record<string, keyof SiteProfilePalette> = {
    '--site-color-primary': 'primary',
    '--site-color-accent': 'accent',
    '--site-color-accent-deep': 'accent_deep',
    '--site-color-primary-light': 'primary_light',
    '--site-color-accent-light': 'accent_light',
    '--site-color-warm': 'warm',
    '--site-color-warm-light': 'warm_light',
    '--site-color-gradient': 'gradient',
  }
  for (const [variable, key] of Object.entries(fromVariables)) {
    const value = nonEmpty(variables[variable])
    if (value && !nonEmpty(merged[key])) merged[key] = value
  }
  return merged
}

function resolveLogo(
  bundle: SiteBundle | null,
  profile: SiteProfile | undefined,
  tokens: ThemeTokens | undefined,
): string {
  const declared = nonEmpty(profile?.brand?.logo?.file) ?? nonEmpty(tokens?.logo)
  if (!declared) return ''
  if (/^(?:[a-z][a-z0-9+.-]*:|\/\/)/i.test(declared)) return declared
  const base = text(bundle?.metadata?.base_path)
  const prefix = base === '' || base === '/' ? '' : `/${base.replace(/^\/+|\/+$/g, '')}`
  const tokenLogo = nonEmpty(tokens?.logo)
  if (tokenLogo) return `${prefix}/${tokenLogo.replace(/^\.?\//, '')}`
  // Profile assets are emitted under the site's assets/ directory.
  const relative = declared.replace(/^\.?\//, '')
  const asset = (bundle?.assets ?? []).find(
    (item) =>
      item.path === `assets/profile/${relative}` ||
      item.path === `assets/${relative}` ||
      item.path === relative,
  )
  const path = asset?.path ?? `assets/${relative}`
  return `${prefix}/${path}`
}

export function resolveBranding(bundle: SiteBundle | null): Branding {
  const profile = bundle?.site_profile
  const tokens = bundle?.theme_tokens
  const palette = paletteOf(profile, tokens)
  const typography = tokens?.typography ?? profile?.typography ?? {}
  const meta = bundle?.metadata ?? {}
  const brand = profile?.brand ?? {}
  const name = nonEmpty(brand.name) ?? nonEmpty(meta.site_name) ?? nonEmpty(profile?.title) ?? nonEmpty(meta.title) ?? 'Documentation'
  const title = nonEmpty(meta.title) ?? nonEmpty(profile?.title) ?? name
  const tagline =
    nonEmpty(profile?.tagline) ??
    (title !== name ? title : '') ??
    ''
  const labelValues = { ...DEFAULT_LABELS }
  const profileLabels = profile?.labels ?? {}
  for (const key of Object.keys(DEFAULT_LABELS) as Array<keyof Labels>) {
    const value = nonEmpty(profileLabels[key])
    if (value) labelValues[key] = value
  }
  if (nonEmpty(profile?.search?.no_results)) {
    labelValues.no_results = text(profile?.search?.no_results)
  }
  const modes = normalizeModes(tokens?.modes, profile?.theme?.modes)
  const defaultMode = pickDefaultMode(tokens?.default_mode, profile?.theme?.default_mode)
  const customized =
    Object.values(palette).some((value) => nonEmpty(value)) ||
    Object.values(typography).some((value) => nonEmpty(value))
  return {
    profileName: nonEmpty(tokens?.profile_name) ?? nonEmpty(tokens?.theme_name) ?? nonEmpty(profile?.id) ?? nonEmpty(profile?.theme?.name) ?? '',
    name,
    tagline,
    title,
    description: nonEmpty(profile?.description) ?? nonEmpty(meta.description) ?? '',
    publisher: nonEmpty(brand.publisher) ?? nonEmpty(profile?.metadata?.publisher) ?? '',
    url: nonEmpty(brand.url) ?? '',
    homeLabel: nonEmpty(brand.home_label) ?? labelValues.home,
    logoSrc: resolveLogo(bundle, profile, tokens),
    logoAlt: nonEmpty(profile?.brand?.logo?.alt) ?? nonEmpty(tokens?.logo_alt) ?? name,
    palette,
    fontBody: nonEmpty(typography.font_body) ?? nonEmpty(tokens?.css_variables?.['--site-font-body']) ?? '',
    fontSans: nonEmpty(typography.font_sans) ?? nonEmpty(tokens?.css_variables?.['--site-font-sans']) ?? '',
    fontMono: nonEmpty(typography.font_mono) ?? nonEmpty(tokens?.css_variables?.['--site-font-mono']) ?? '',
    fontUrl: nonEmpty(typography.font_url) ?? nonEmpty(tokens?.font_url) ?? '',
    modes,
    defaultMode,
    stylesheet: nonEmpty(tokens?.stylesheet) ?? nonEmpty(profile?.theme?.stylesheet) ?? '',
    searchEnabled: profile?.search?.enabled !== false && (bundle?.search?.documents?.length ?? 0) > 0,
    searchPlaceholder: nonEmpty(profile?.search?.placeholder) ?? 'Search titles, headings, and pages…',
    searchMinimumQueryLength: Math.max(0, Number(profile?.search?.minimum_query_length ?? 0) || 0),
    labels: labelValues,
    reducedMotion: profile?.accessibility?.reduced_motion !== false,
    customized,
  }
}

export function normalizeModes(...lists: Array<string[] | undefined>): string[] {
  const seen = new Set<string>()
  const result: string[] = []
  for (const list of lists) {
    for (const raw of list ?? []) {
      const value = text(raw)
      if (!value || seen.has(value)) continue
      seen.add(value)
      result.push(value)
    }
  }
  if (result.length === 0) return [...DEFAULT_MODES]
  if (!seen.has('system')) result.push('system')
  return result
}

export function pickDefaultMode(...candidates: Array<string | undefined>): string {
  for (const candidate of candidates) {
    const value = text(candidate)
    if (value) return value
  }
  return 'system'
}

// -- CSS variables ----------------------------------------------------------

const DEFAULT_FONTS: CssVariables = {
  '--site-font-body': '"Inter", ui-sans-serif, system-ui, -apple-system, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif',
  '--site-font-sans': '"Inter", ui-sans-serif, system-ui, -apple-system, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif',
  '--site-font-mono': 'ui-monospace, SFMono-Regular, "SF Mono", Menlo, Consolas, "Liberation Mono", monospace',
}

function fontFamily(value: string): string {
  const clean = value.replace(/["\\]/g, '').trim()
  if (!clean) return ''
  return `"${clean}", system-ui, sans-serif`
}

/**
 * Brand tokens that do not change with the theme mode: palette reference
 * values, fonts and brand identity. Applied before the mode-specific set.
 */
export function brandVariables(branding: Branding, bundle?: SiteBundle | null): CssVariables {
  const variables: CssVariables = {}
  const palette = branding.palette
  const primary = nonEmpty(palette.primary)
  const accent = nonEmpty(palette.accent)
  if (primary) variables['--site-brand-primary'] = primary
  if (accent) variables['--site-brand-accent'] = accent
  const accentDeep = nonEmpty(palette.accent_deep) ?? accent
  if (accentDeep) variables['--site-brand-accent-deep'] = accentDeep
  if (nonEmpty(palette.primary_light)) variables['--site-brand-primary-light'] = text(palette.primary_light)
  if (nonEmpty(palette.accent_light)) variables['--site-brand-accent-light'] = text(palette.accent_light)
  if (nonEmpty(palette.warm)) variables['--site-warm'] = text(palette.warm)
  if (nonEmpty(palette.warm_light)) variables['--site-warm-light'] = text(palette.warm_light)
  const gradient = nonEmpty(palette.gradient)
  variables['--site-brand-gradient'] = gradient
    ? gradient
    : primary && accent
      ? `linear-gradient(135deg, ${primary} 0%, ${accent} 100%)`
      : 'linear-gradient(90deg, var(--site-accent), color-mix(in srgb, var(--site-accent) 65%, #7dd3fc))'
  if (branding.fontBody) variables['--site-font-body'] = fontFamily(branding.fontBody)
  if (branding.fontSans) variables['--site-font-sans'] = fontFamily(branding.fontSans)
  if (branding.fontMono) {
    const clean = branding.fontMono.replace(/["\\]/g, '').trim()
    variables['--site-font-mono'] = `"${clean}", ui-monospace, monospace`
  }
  // Token variables published by the serializer (theme.css parity).
  for (const [key, value] of Object.entries(bundle?.theme_tokens?.css_variables ?? {})) {
    if (!key.startsWith('--')) continue
    if (key === '--site-font-body' || key === '--site-font-sans' || key === '--site-font-mono') continue
    variables[key] = String(value)
  }
  for (const [key, value] of Object.entries(variables)) {
    if (value === '') delete variables[key]
  }
  return { ...DEFAULT_FONTS, ...variables }
}

export function isDarkMode(mode: string): boolean {
  return mode === 'dark' || mode === 'oled' || mode === 'night'
}

/** Perceived luminance of a #rrggbb colour (or null when unknown). */
export function luminance(color: string): number | null {
  const match = color.trim().match(/^#([0-9a-f]{6})$/i)
  if (!match) return null
  const hex = match[1]
  const channel = (index: number): number => {
    const value = parseInt(hex.slice(index, index + 2), 16) / 255
    return value <= 0.03928 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4
  }
  return 0.2126 * channel(0) + 0.7152 * channel(2) + 0.0722 * channel(4)
}

/**
 * Mode-specific variables derived from the brand palette. Light mode uses
 * the deep accent for text contrast; dark, sepia and OLED modes lighten the
 * accent with color-mix() so a single palette serves every mode.
 */
export function modeVariables(branding: Branding, mode: string): CssVariables {
  const variables: CssVariables = {}
  const primary = nonEmpty(branding.palette.primary)
  const accent = nonEmpty(branding.palette.accent)
  const accentDeep = nonEmpty(branding.palette.accent_deep) ?? accent
  const primaryLight = nonEmpty(branding.palette.primary_light)
  const accentLight = nonEmpty(branding.palette.accent_light)
  const warm = nonEmpty(branding.palette.warm)
  const warmLight = nonEmpty(branding.palette.warm_light)
  const dark = isDarkMode(mode)

  if (dark) {
    if (accentDeep) variables['--site-accent'] = `color-mix(in oklab, ${accentDeep} 72%, white)`
    if (accent) variables['--site-accent-soft'] = `color-mix(in srgb, ${accent} 22%, transparent)`
    if (primary) {
      variables['--site-topbar-bg'] =
        mode === 'oled'
          ? 'color-mix(in srgb, #000000 88%, transparent)'
          : `color-mix(in srgb, ${primary} 55%, #0a0d12)`
      variables['--site-sidebar-bg'] =
        mode === 'oled'
          ? '#030303'
          : `color-mix(in srgb, ${primary} 14%, #0b0f14)`
      variables['--site-bg'] =
        mode === 'oled' ? '#000000' : `color-mix(in srgb, ${primary} 16%, #0a0d12)`
      variables['--site-surface'] =
        mode === 'oled' ? '#060606' : `color-mix(in srgb, ${primary} 22%, #10151b)`
      variables['--site-surface-2'] =
        mode === 'oled' ? '#0f0f0f' : `color-mix(in srgb, ${primary} 26%, #171d25)`
      variables['--site-border'] =
        mode === 'oled' ? '#1c1c1c' : `color-mix(in srgb, ${primary} 40%, #2a3340)`
    }
    if (warm) variables['--site-mark-bg'] = `color-mix(in srgb, ${warm} 32%, #1a1206)`
    variables['--site-topbar-text'] = '#ffffff'
    variables['--site-topbar-muted'] = 'rgba(255, 255, 255, 0.72)'
    variables['--site-topbar-border'] = 'rgba(255, 255, 255, 0.12)'
    variables['--site-topbar-control-bg'] = 'rgba(255, 255, 255, 0.1)'
    variables['--site-topbar-hover'] = 'rgba(255, 255, 255, 0.18)'
  } else if (mode === 'sepia') {
    if (accentDeep) variables['--site-accent'] = `color-mix(in oklab, ${accentDeep} 82%, #10241f)`
    if (accent) variables['--site-accent-soft'] = `color-mix(in srgb, ${accent} 16%, transparent)`
    if (warmLight) variables['--site-bg'] = warmLight
    if (primary) {
      variables['--site-topbar-bg'] = `color-mix(in srgb, ${primary} 92%, ${warmLight ?? '#fbf6e8'})`
      variables['--site-sidebar-bg'] = `color-mix(in srgb, ${primaryLight ?? primary} 55%, ${warmLight ?? '#fbf6e8'})`
    }
    variables['--site-topbar-text'] = '#ffffff'
    variables['--site-topbar-muted'] = 'rgba(255, 255, 255, 0.78)'
    variables['--site-topbar-border'] = 'rgba(255, 255, 255, 0.16)'
    variables['--site-topbar-control-bg'] = 'rgba(255, 255, 255, 0.12)'
    variables['--site-topbar-hover'] = 'rgba(255, 255, 255, 0.2)'
  } else {
    if (accentDeep) {
      // Deepen the accent slightly on light canvas for WCAG AA text contrast.
      variables['--site-accent'] = `color-mix(in oklab, ${accentDeep} 86%, #03202a)`
    }
    if (accent) {
      variables['--site-accent-soft'] =
        accentLight ?? `color-mix(in srgb, ${accent} 12%, transparent)`
    }
    if (primaryLight) variables['--site-sidebar-bg'] = primaryLight
    if (primary) {
      variables['--site-topbar-bg'] = primary
      const isDarkTopbar = (luminance(primary) ?? 0) < 0.35
      variables['--site-topbar-text'] = isDarkTopbar ? '#ffffff' : '#0b1220'
      variables['--site-topbar-muted'] =
        isDarkTopbar ? 'rgba(255, 255, 255, 0.74)' : 'rgba(11, 18, 32, 0.66)'
      variables['--site-topbar-border'] = 'rgba(255, 255, 255, 0.14)'
      if (isDarkTopbar) {
        variables['--site-topbar-control-bg'] = 'rgba(255, 255, 255, 0.1)'
        variables['--site-topbar-hover'] = 'rgba(255, 255, 255, 0.18)'
      }
    }
    if (warm) variables['--site-mark-bg'] = warmLight ?? warm
  }
  for (const [key, value] of Object.entries(variables)) {
    if (!value || value === '') delete variables[key]
  }
  return variables
}

export function darkModeVariables(branding: Branding, mode: string): CssVariables {
  return isDarkMode(mode) ? modeVariables(branding, mode) : {}
}

/** Serialize variables to a CSS declaration block body. */
export function variablesToCss(variables: CssVariables, selector: string): string {
  const entries = Object.entries(variables).filter(([, value]) => text(value) !== '')
  if (entries.length === 0) return ''
  const body = entries.map(([key, value]) => `  ${key}: ${value};`).join('\n')
  return `${selector} {\n${body}\n}`
}

/**
 * Inject (or replace) a style element carrying the profile variables for
 * every theme mode. Used by the SPA runtime so a profile brands the site
 * even when the serializer could not emit assets/theme.css.
 */
export function injectProfileStyle(id: string, branding: Branding, bundle?: SiteBundle | null): void {
  if (typeof document === 'undefined' || !document.head) return
  const blocks = [
    variablesToCss(brandVariables(branding, bundle), ':root'),
    ...branding.modes
      .filter((mode) => mode !== 'system')
      .map((mode) => variablesToCss(modeVariables(branding, mode), `:root[data-theme="${mode}"]`)),
  ].filter(Boolean)
  if (blocks.length === 0) return
  const existing = document.head.querySelector(`style[data-metanorma-profile="${id}"]`)
  const style = (existing as HTMLStyleElement | null) ?? document.createElement('style')
  style.setAttribute('data-metanorma-profile', id)
  style.textContent = blocks.join('\n')
  if (!existing) document.head.appendChild(style)
}

/** Add a <link> for the profile web font stylesheet exactly once. */
export function ensureFontLink(fontUrl: string, baseHref?: string): void {
  const url = text(fontUrl)
  if (!url || typeof document === 'undefined' || !document.head) return
  if (!/^(?:https?:)?\/\//i.test(url) && !url.startsWith('/')) return
  const selector = 'link[data-metanorma-font]'
  const existing = document.head.querySelector(selector) as HTMLLinkElement | null
  const href = url.startsWith('/') && baseHref ? `${baseHref.replace(/\/+$/, '')}${url}` : url
  if (existing) {
    if (existing.getAttribute('href') !== href) existing.setAttribute('href', href)
    return
  }
  const preconnect = document.createElement('link')
  preconnect.setAttribute('rel', 'preconnect')
  preconnect.setAttribute('data-metanorma-font', 'preconnect')
  try {
    preconnect.setAttribute('href', new URL(href).origin)
    document.head.appendChild(preconnect)
  } catch {
    // Non-absolute font URLs need no preconnect.
  }
  const link = document.createElement('link')
  link.setAttribute('rel', 'stylesheet')
  link.setAttribute('data-metanorma-font', 'stylesheet')
  link.setAttribute('href', href)
  document.head.appendChild(link)
}

// -- navigation metadata -----------------------------------------------

/** Find the navigation entry describing a route (doctype, status, …). */
export function findNavigationEntry(
  entries: NavigationEntry[] | undefined | null,
  route: BundleRoute | null | undefined,
): NavigationEntry | null {
  const target = normalizeHrefPath(route?.path ?? '')
  if (!target || target === '/') return null
  const visit = (list: NavigationEntry[]): NavigationEntry | null => {
    for (const entry of list ?? []) {
      if (entry.route && normalizeHrefPath(entry.route) === target) return entry
      const found = visit(entry.children ?? [])
      if (found) return found
    }
    return null
  }
  return visit(entries ?? [])
}
