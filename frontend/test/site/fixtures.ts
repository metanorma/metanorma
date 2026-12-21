import type { RouteChunk, SiteBundle } from '@/site/types'

export function buildSiteBundle(overrides: Partial<SiteBundle> = {}): SiteBundle {
  return {
    schema_version: '1.0',
    contract_version: '1.0',
    metadata: {
      title: 'Atlas Site',
      description: 'Atlas documents and reference pages',
      site_name: 'Atlas Docs',
      language: 'en',
      direction: 'ltr',
      base_url: 'https://example.org/docs',
      start_route: '/docs/overview.html',
      keywords: ['atlas', 'lantern'],
    },
    routes: [
      {
        path: '/docs/overview.html',
        title: 'Overview',
        kind: 'clause',
        entry_id: 'overview',
        variant: 'locale=en,edition=1',
        locale: 'en',
        edition: '1',
        data_chunk: 'data/overview.json',
        canonical: true,
        aliases: ['/docs/old-overview.html'],
      },
      {
        path: '/docs/details.html',
        title: 'Details',
        kind: 'clause',
        entry_id: 'details',
        variant: 'locale=en,edition=1',
        locale: 'en',
        edition: '1',
        data_chunk: 'data/details.json',
        canonical: true,
        aliases: [],
      },
      {
        path: '/docs/fr/overview.html',
        title: 'Aperçu',
        kind: 'clause',
        entry_id: 'overview-fr',
        variant: 'locale=fr,edition=1',
        locale: 'fr',
        edition: '1',
        data_chunk: 'data/fr-overview.json',
        canonical: true,
        aliases: [],
      },
    ],
    view_entries: [
      {
        id: 'overview',
        route: '/docs/overview.html',
        title: 'Overview',
        node_type: 'clause',
        variant: 'locale=en,edition=1',
        locale: 'en',
        edition: '1',
        ancestors: ['pub', 'guide'],
      },
      {
        id: 'details',
        route: '/docs/details.html',
        title: 'Details',
        node_type: 'clause',
        variant: 'locale=en,edition=1',
        locale: 'en',
        edition: '1',
        parent_id: 'overview',
        ancestors: ['pub', 'guide'],
      },
      {
        id: 'overview-fr',
        route: '/docs/fr/overview.html',
        title: 'Aperçu',
        node_type: 'clause',
        variant: 'locale=fr,edition=1',
        locale: 'fr',
        edition: '1',
        ancestors: ['pub', 'guide'],
      },
    ],
    navigation: [
      {
        id: 'main',
        title: 'Atlas Site',
        entries: [
          {
            label: 'Atlas Guide',
            title: 'Atlas Guide',
            kind: 'publication',
            children: [
              {
                label: 'Overview',
                title: 'Overview',
                route: '/docs/overview.html',
                kind: 'clause',
                children: [],
              },
              {
                label: 'Details',
                title: 'Details',
                route: '/docs/details.html',
                kind: 'clause',
                children: [],
              },
            ],
          },
        ],
      },
      {
        id: 'main-fr',
        title: 'Atlas Site (fr)',
        variant: 'locale=fr,edition=1',
        entries: [
          {
            label: 'Aperçu',
            title: 'Aperçu',
            route: '/docs/fr/overview.html',
            kind: 'clause',
            children: [],
          },
        ],
      },
    ],
    variants: [
      {
        name: 'locale',
        label: 'Locale',
        values: [
          { value: 'en', label: 'English', route: '/docs/overview.html', default: true },
          { value: 'fr', label: 'Français', route: '/docs/fr/overview.html', default: false },
        ],
      },
      {
        name: 'edition',
        label: 'Edition',
        values: [
          { value: '1', label: 'Edition 1', route: '/docs/overview.html', default: true },
        ],
      },
    ],
    search: {
      documents: [
        {
          id: 'overview',
          route: '/docs/overview.html',
          title: 'Overview',
          kind: 'clause',
          variant: 'locale=en,edition=1',
          headings: ['Atlas Guide', 'Overview'],
          excerpt: 'Introduces the lantern atlas.',
          facets: { kind: ['clause'] },
        },
        {
          id: 'details',
          route: '/docs/details.html',
          title: 'Details',
          kind: 'clause',
          variant: 'locale=en,edition=1',
          headings: ['Atlas parts'],
          excerpt: 'Detailed assembly instructions.',
          facets: { kind: ['clause'] },
        },
        {
          id: 'overview-fr',
          route: '/docs/fr/overview.html',
          title: 'Aperçu',
          kind: 'clause',
          variant: 'locale=fr,edition=1',
          headings: ['Guide Atlas'],
          excerpt: 'Présente l’atlas.',
          facets: { kind: ['clause'] },
        },
      ],
      facets: { kind: ['clause'] },
    },
    theme: { kind: 'theme', name: 'default-docs', version: '1' },
    profiles: [{ kind: 'site', name: 'atlas-site', version: '1' }],
    assets: [
      {
        path: 'assets/app.iife.js',
        kind: 'script',
        media_type: 'text/javascript',
        preload: true,
      },
      { path: 'assets/app.css', kind: 'stylesheet', media_type: 'text/css' },
    ],
    redirects: [
      { from: '/docs/legacy.html', to: '/docs/overview.html', status: 301 },
    ],
    ...overrides,
  }
}

export const overviewChunk: RouteChunk = {
  route: {
    path: '/docs/overview.html',
    title: 'Overview',
    kind: 'clause',
    canonical_url: 'https://example.org/docs/overview.html',
    data_chunk: 'data/overview.json',
  },
  entries: [
    {
      id: 'overview',
      route: '/docs/overview.html',
      title: 'Overview',
      node_type: 'clause',
      numbering: '1',
      anchor: 'overview',
      description: 'The purpose of the atlas.',
      breadcrumb: [
        { id: 'pub', kind: 'publication', title: 'Atlas Guide' },
        {
          id: 'overview',
          kind: 'clause',
          title: 'Overview',
          route: '/docs/overview.html',
        },
      ],
      links: [
        {
          type: 'xref',
          target: 'details',
          title: 'Details',
          route: '/docs/details.html',
        },
      ],
      content: {
        media_type: 'text/html',
        html:
          '<h1>1 Overview</h1><p>Welcome to the <strong>atlas</strong>.</p>' +
          '<h2 id="scope">1.1 Scope</h2><p>Scope body.</p>' +
          '<h3 id="scope-more">1.1.1 More</h3><p>More detail.</p>' +
          '<p><a href="/docs/details.html#assembly">Assembly</a></p>',
      },
    },
  ],
}

export const detailsChunk: RouteChunk = {
  route: {
    path: '/docs/details.html',
    title: 'Details',
    kind: 'clause',
    canonical_url: 'https://example.org/docs/details.html',
    data_chunk: 'data/details.json',
  },
  entries: [
    {
      id: 'details',
      route: '/docs/details.html',
      title: 'Details',
      node_type: 'clause',
      numbering: '2',
      anchor: 'details',
      description: 'The details page.',
      breadcrumb: [
        { id: 'pub', kind: 'publication', title: 'Atlas Guide' },
        {
          id: 'details',
          kind: 'clause',
          title: 'Details',
          route: '/docs/details.html',
        },
      ],
      links: [],
      content: {
        media_type: 'text/html',
        html:
          '<h1>2 Details</h1><p>Details body.</p>' +
          '<h2 id="assembly">2.1 Assembly</h2><p>Assembly steps.</p>',
      },
    },
  ],
}

export const frOverviewChunk: RouteChunk = {
  route: {
    path: '/docs/fr/overview.html',
    title: 'Aperçu',
    kind: 'clause',
    canonical_url: 'https://example.org/docs/fr/overview.html',
    data_chunk: 'data/fr-overview.json',
  },
  entries: [
    {
      id: 'overview-fr',
      route: '/docs/fr/overview.html',
      title: 'Aperçu',
      node_type: 'clause',
      numbering: '1',
      anchor: 'overview-fr',
      breadcrumb: [
        { id: 'pub', kind: 'publication', title: 'Guide Atlas' },
        {
          id: 'overview-fr',
          kind: 'clause',
          title: 'Aperçu',
          route: '/docs/fr/overview.html',
        },
      ],
      links: [],
      content: {
        media_type: 'text/html',
        html: '<h1>1 Aperçu</h1><p>Contenu français.</p>',
      },
    },
  ],
}

export function makeFetchMock(
  bundle: SiteBundle = buildSiteBundle(),
  chunks: Record<string, RouteChunk> = {
    'data/overview.json': overviewChunk,
    'data/details.json': detailsChunk,
    'data/fr-overview.json': frOverviewChunk,
  },
  overrides: Record<string, () => Promise<{ ok: boolean; status: number; json: () => Promise<unknown> }>> = {},
) {
  return async (input: RequestInfo | URL): Promise<Response> => {
    const url = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url
    for (const [suffix, handler] of Object.entries(overrides)) {
      if (url.endsWith(suffix)) {
        return (await handler()) as unknown as Response
      }
    }
    if (url.endsWith('site-bundle.json')) {
      return {
        ok: true,
        status: 200,
        json: async () => JSON.parse(JSON.stringify(bundle)),
      } as unknown as Response
    }
    for (const [chunkPath, chunk] of Object.entries(chunks)) {
      if (url.endsWith(chunkPath)) {
        return {
          ok: true,
          status: 200,
          json: async () => JSON.parse(JSON.stringify(chunk)),
        } as unknown as Response
      }
    }
    return {
      ok: false,
      status: 404,
      json: async () => ({}),
    } as unknown as Response
  }
}
