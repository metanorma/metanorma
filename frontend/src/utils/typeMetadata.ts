/**
 * Canonical metadata for Metanorma section types.
 *
 * The section types and metadata are generated from the rendering contract
 * model (frontend/src/types/rendering-contract.ts); this module re-exports
 * them in the shapes used by the SPA components.
 */

import {
  SECTION_BADGE_CLASSES,
  SECTION_LABELS,
  SECTION_META as GENERATED_SECTION_META,
  SECTION_TYPES as CONTRACT_SECTION_TYPES,
} from '@/types/rendering-contract'
import type { SectionMeta as ContractSectionMeta } from '@/types/rendering-contract'

export const SECTION_TYPES = new Set<string>(CONTRACT_SECTION_TYPES)

export function isSectionType(type: string): boolean {
  return SECTION_TYPES.has(type)
}

export type SectionMeta = ContractSectionMeta

export const SECTION_META: Record<string, SectionMeta> = GENERATED_SECTION_META

export function getTypeBadgeClass(type: string): string {
  return SECTION_BADGE_CLASSES[type] ?? 'badge-neutral'
}

export function getTypeLabel(type: string): string {
  return SECTION_LABELS[type] ?? ''
}
