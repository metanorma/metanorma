// SiteBundle schema/contract version compatibility.
//
// Mirrors `Metanorma::Document::SiteBundle::Compatibility`: versions are
// `major.minor` (a patch segment is ignored for compatibility). A runtime
// supports any bundle with the same major version and a minor version no
// newer than its own.

import type { CompatibilityDiagnostic } from '../types'

export const SUPPORTED_SCHEMA_VERSION = '1.0'
export const SUPPORTED_CONTRACT_VERSION = '1.0'

const VERSION_PATTERN = /^(\d+)\.(\d+)(?:\.(\d+))?$/

export function parseVersion(version: unknown): [number, number, number] | null {
  const match = VERSION_PATTERN.exec(String(version ?? '').trim())
  if (!match) return null
  return [
    Number.parseInt(match[1], 10),
    Number.parseInt(match[2], 10),
    Number.parseInt(match[3] ?? '0', 10),
  ]
}

export function compatibleVersions(
  actual: [number, number, number],
  runtime: [number, number, number],
): boolean {
  return actual[0] === runtime[0] && actual[1] <= runtime[1]
}

export function versionDiagnostics(input: {
  field: string
  actual: string | undefined
  runtime: string
  codePrefix: string
}): CompatibilityDiagnostic[] {
  const runtimeVersion = parseVersion(input.runtime)
  if (!runtimeVersion) {
    throw new Error(`invalid runtime version ${JSON.stringify(input.runtime)}`)
  }
  const actualVersion = parseVersion(input.actual)
  if (!actualVersion) {
    return [
      {
        severity: 'error',
        code: `${input.codePrefix}_invalid`,
        field: input.field,
        message: `${input.field} ${JSON.stringify(input.actual ?? null)} is not a supported version string`,
        expected: input.runtime,
        actual: input.actual,
      },
    ]
  }
  if (compatibleVersions(actualVersion, runtimeVersion)) return []
  return [
    {
      severity: 'error',
      code: `${input.codePrefix}_incompatible`,
      field: input.field,
      message: `${input.field} ${input.actual} is not supported by runtime ${input.runtime}`,
      expected: input.runtime,
      actual: input.actual,
    },
  ]
}

export interface VersionedBundle {
  schema_version?: string
  contract_version?: string
}

export function checkCompatibility(
  bundle: VersionedBundle,
  runtimeSchemaVersion: string = SUPPORTED_SCHEMA_VERSION,
  runtimeContractVersion: string = SUPPORTED_CONTRACT_VERSION,
): CompatibilityDiagnostic[] {
  return [
    ...versionDiagnostics({
      field: 'schema_version',
      actual: bundle.schema_version,
      runtime: runtimeSchemaVersion,
      codePrefix: 'schema_version',
    }),
    ...versionDiagnostics({
      field: 'contract_version',
      actual: bundle.contract_version,
      runtime: runtimeContractVersion,
      codePrefix: 'contract_version',
    }),
  ]
}

export function shellVersionDiagnostics(input: {
  schemaVersion?: string
  contractVersion?: string
  runtimeSchemaVersion?: string
  runtimeContractVersion?: string
}): CompatibilityDiagnostic[] {
  const diagnostics: CompatibilityDiagnostic[] = []
  if (input.schemaVersion) {
    diagnostics.push(
      ...versionDiagnostics({
        field: 'declared_schema_version',
        actual: input.schemaVersion,
        runtime: input.runtimeSchemaVersion ?? SUPPORTED_SCHEMA_VERSION,
        codePrefix: 'runtime_schema_version',
      }),
    )
  }
  if (input.contractVersion) {
    diagnostics.push(
      ...versionDiagnostics({
        field: 'declared_contract_version',
        actual: input.contractVersion,
        runtime: input.runtimeContractVersion ?? SUPPORTED_CONTRACT_VERSION,
        codePrefix: 'runtime_contract_version',
      }),
    )
  }
  return diagnostics
}

export function dedupeDiagnostics(
  diagnostics: CompatibilityDiagnostic[],
): CompatibilityDiagnostic[] {
  const seen = new Set<string>()
  const result: CompatibilityDiagnostic[] = []
  for (const diagnostic of diagnostics) {
    const key = `${diagnostic.code}|${diagnostic.field}|${diagnostic.message}`
    if (seen.has(key)) continue
    seen.add(key)
    result.push(diagnostic)
  }
  return result
}
