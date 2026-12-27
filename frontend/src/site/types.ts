// Static site contract consumed by the reference SPA runtime.
//
// These interfaces mirror the serialized `Metanorma::Document::SiteBundle`
// models (key_value JSON) and the route data chunks emitted by `site-spa`.
// The wire contract is language-neutral; keep this file as the TypeScript
// view of that contract.

export interface SiteMetadata {
  title?: string
  description?: string
  site_name?: string
  language?: string
  direction?: string
  base_url?: string
  base_path?: string
  start_route?: string
  keywords?: string[]
  edit_url?: string
}

export interface BundleRoute {
  path: string
  title?: string
  kind?: string
  entry_id?: string
  variant?: string
  locale?: string
  edition?: string
  data_chunk?: string
  canonical?: boolean
  aliases?: string[]
}

export interface BundleViewEntry {
  id: string
  route?: string
  title?: string
  node_type?: string
  variant?: string
  locale?: string
  edition?: string
  parent_id?: string
  ancestors?: string[]
}

export interface NavigationEntry {
  label?: string
  title?: string
  route?: string
  kind?: string
  numbering?: string
  description?: string
  identifier?: string
  doctype?: string
  status?: string
  edition?: string
  date?: string
  children?: NavigationEntry[]
}

export interface NavigationTree {
  id?: string
  title?: string
  variant?: string
  entries?: NavigationEntry[]
}

export interface VariantValue {
  value: string
  label?: string
  route?: string
  default?: boolean
  prerelease?: boolean
}

export interface VariantIndex {
  name: string
  label?: string
  values?: VariantValue[]
}

export interface SearchDocument {
  id: string
  route?: string
  title?: string
  kind?: string
  variant?: string
  headings?: string[]
  excerpt?: string
  facets?: Record<string, string[]>
}

export interface SearchIndex {
  documents?: SearchDocument[]
  facets?: Record<string, string[]>
}

export interface ThemeProfileRef {
  kind?: string
  name?: string
  version?: string
  checksum?: string
}

export interface AssetRef {
  path: string
  kind?: string
  media_type?: string
  checksum?: string
  size?: number
  immutable?: boolean
  preload?: boolean
}

export interface BundleRedirect {
  from: string
  to: string
  status?: number
  reason?: string
}

export interface SiteSocial {
  image?: string
  image_alt?: string
  open_graph_type?: string
  twitter_card?: string
}

export interface SiteProfileLogo {
  file?: string
  alt?: string
}

export interface SiteProfileBrand {
  name?: string
  publisher?: string
  url?: string
  home_label?: string
  logo?: SiteProfileLogo
}

export interface SiteProfilePalette {
  primary?: string
  accent?: string
  accent_deep?: string
  primary_light?: string
  accent_light?: string
  warm?: string
  warm_light?: string
  gradient?: string
}

export interface SiteProfileTypography {
  font_body?: string
  font_sans?: string
  font_mono?: string
  font_url?: string
}

export interface SiteProfileLabels {
  home?: string
  documents?: string
  all_documents?: string
  contents?: string
  on_this_page?: string
  previous?: string
  next?: string
  search?: string
  no_results?: string
  skip_to_content?: string
  not_found?: string
}

export interface SiteProfileSearch {
  enabled?: boolean
  placeholder?: string
  shortcut?: string
  minimum_query_length?: number
  no_results?: string
}

export interface SiteProfileAccessibility {
  standard?: string
  skip_link?: boolean
  landmarks?: boolean
  focus_visible?: boolean
  reduced_motion?: boolean
  minimum_contrast_ratio?: number
}

export interface SiteProfileTheme {
  name?: string
  default_mode?: string
  modes?: string[]
  stylesheet?: string
}

export interface SiteProfileMetadata {
  site_name?: string
  locale?: string
  publisher?: string
  keywords?: string[]
  color_scheme?: string
  social?: SiteSocial
}

export interface SiteProfile {
  schema_version?: number
  id?: string
  title?: string
  tagline?: string
  description?: string
  language?: string
  direction?: string
  labels?: SiteProfileLabels
  brand?: SiteProfileBrand
  palette?: SiteProfilePalette
  typography?: SiteProfileTypography
  search?: SiteProfileSearch
  theme?: SiteProfileTheme
  accessibility?: SiteProfileAccessibility
  metadata?: SiteProfileMetadata
}

export interface ThemeTokens {
  theme_name?: string
  profile_name?: string
  default_mode?: string
  modes?: string[]
  font_url?: string
  stylesheet?: string
  stylesheet_source?: string
  logo?: string
  logo_alt?: string
  palette?: Record<string, string>
  typography?: Record<string, string>
  css_variables?: Record<string, string>
}

export interface SiteBundle {
  schema_version?: string
  contract_version?: string
  metadata?: SiteMetadata
  routes?: BundleRoute[]
  view_entries?: BundleViewEntry[]
  navigation?: NavigationTree[]
  variants?: VariantIndex[]
  search?: SearchIndex
  theme?: ThemeProfileRef
  theme_tokens?: ThemeTokens
  site_profile?: SiteProfile
  profiles?: ThemeProfileRef[]
  assets?: AssetRef[]
  redirects?: BundleRedirect[]
}

export interface BreadcrumbItem {
  id?: string
  kind?: string
  title?: string
  route?: string
}

export interface EntryLink {
  type?: string
  target?: string
  title?: string
  route?: string
}

export interface EntryContent {
  media_type?: string
  html?: string
  text?: string
  source_ref?: string
  headings?: HeadingItem[]
}

export interface ChunkAlternate {
  hreflang?: string
  path?: string
  href?: string
}

export interface ChunkRoute {
  path?: string
  file_path?: string
  layout_path?: string
  key?: string
  title?: string
  kind?: string
  entry_ids?: string[]
  primary_entry_id?: string
  variant?: string
  locale?: string
  edition?: string
  canonical?: boolean
  canonical_url?: string
  aliases?: string[]
  alternates?: ChunkAlternate[]
  data_chunk?: string
}

export interface ChunkEntry {
  id: string
  route?: string
  title?: string
  node_type?: string
  variant?: string
  locale?: string
  edition?: string
  address?: string
  anchor?: string
  numbering?: string
  level?: number
  parent_id?: string
  ancestors?: string[]
  breadcrumb?: BreadcrumbItem[]
  description?: string
  links?: EntryLink[]
  canonical_identity?: string
  content?: EntryContent
}

export interface RouteChunk {
  route?: ChunkRoute
  entries?: ChunkEntry[]
}

export interface CompatibilityDiagnostic {
  severity: 'error' | 'warning'
  code: string
  field: string
  message: string
  expected?: string
  actual?: string
}

export interface BootConfig {
  bundleUrl: string
  startRoute?: string
  basePath?: string
  fallback?: string
  contractVersion?: string
  schemaVersion?: string
}

export type NavigationKind = 'initial' | 'push' | 'replace' | 'pop'

export interface NavigationMeta {
  sequence: number
  kind: NavigationKind
  hash: string
  restoreScroll: number | null
  focus: boolean
  sameRoute: boolean
}

export interface HeadingItem {
  id: string
  text: string
  level: number
}
