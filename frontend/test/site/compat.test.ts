import { describe, it, expect } from 'vitest'
import {
  checkCompatibility,
  compatibleVersions,
  dedupeDiagnostics,
  parseVersion,
  shellVersionDiagnostics,
  versionDiagnostics,
} from '@/site/utils/compat'

describe('version compatibility', () => {
  it('parses version strings', () => {
    expect(parseVersion('1.0')).toEqual([1, 0, 0])
    expect(parseVersion('2.3.4')).toEqual([2, 3, 4])
    expect(parseVersion('1')).toBeNull()
    expect(parseVersion('')).toBeNull()
  })

  it('matches the runtime compatibility rule', () => {
    expect(compatibleVersions([1, 0, 0], [1, 0, 0])).toBe(true)
    expect(compatibleVersions([1, 0, 0], [1, 1, 0])).toBe(true)
    expect(compatibleVersions([1, 1, 0], [1, 0, 0])).toBe(false)
    expect(compatibleVersions([2, 0, 0], [1, 1, 0])).toBe(false)
  })

  it('reports structured diagnostics for newer versions', () => {
    const diagnostics = checkCompatibility({
      schema_version: '1.2',
      contract_version: '2.0',
    })
    expect(diagnostics).toHaveLength(2)
    const schema = diagnostics.find((d) => d.field === 'schema_version')
    expect(schema?.code).toBe('schema_version_incompatible')
    expect(schema?.expected).toBe('1.0')
    expect(schema?.actual).toBe('1.2')
    expect(schema?.severity).toBe('error')
    const contract = diagnostics.find((d) => d.field === 'contract_version')
    expect(contract?.code).toBe('contract_version_incompatible')
  })

  it('accepts an older bundle minor version', () => {
    expect(checkCompatibility({ schema_version: '1.0', contract_version: '1.0' })).toEqual([])
    expect(
      checkCompatibility(
        { schema_version: '1.0', contract_version: '1.0' },
        '1.1',
        '1.1',
      ),
    ).toEqual([])
  })

  it('reports invalid version strings', () => {
    const diagnostics = versionDiagnostics({
      field: 'schema_version',
      actual: 'v1',
      runtime: '1.0',
      codePrefix: 'schema_version',
    })
    expect(diagnostics[0]?.code).toBe('schema_version_invalid')
  })

  it('checks shell-declared versions against the runtime', () => {
    expect(
      shellVersionDiagnostics({
        schemaVersion: '1.0',
        contractVersion: '1.0',
      }),
    ).toEqual([])
    const diagnostics = shellVersionDiagnostics({
      schemaVersion: '1.0',
      contractVersion: '1.5',
    })
    expect(diagnostics.map((d) => d.code)).toContain('runtime_contract_version_incompatible')
    expect(diagnostics[0]?.field).toBe('declared_contract_version')
  })

  it('dedupes identical diagnostics', () => {
    const diagnostics = versionDiagnostics({
      field: 'schema_version',
      actual: '2.0',
      runtime: '1.0',
      codePrefix: 'schema_version',
    })
    expect(dedupeDiagnostics([...diagnostics, ...diagnostics])).toHaveLength(1)
  })
})
