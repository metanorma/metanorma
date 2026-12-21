<template>
  <footer class="site-footer" role="contentinfo">
    <div class="footer-inner">
      <p class="footer-site">{{ site.siteName || site.metadata.title || 'Documentation' }}</p>
      <p v-if="site.metadata.description" class="footer-description">
        {{ site.metadata.description }}
      </p>
      <p class="footer-meta">
        <span v-if="site.metadata.keywords && site.metadata.keywords.length > 0" class="footer-item">
          {{ site.metadata.keywords.join(' · ') }}
        </span>
        <span v-if="site.bundle?.theme?.name" class="footer-item">
          Theme: {{ site.bundle.theme.name }}
        </span>
        <span v-if="site.bundle?.schema_version" class="footer-item">
          Site data contract {{ site.bundle.schema_version }}
        </span>
      </p>
    </div>
  </footer>
</template>

<script setup lang="ts">
import { useSiteStore } from '../stores/siteStore'

const site = useSiteStore()
</script>

<style scoped>
.site-footer {
  width: 100%; max-width: var(--site-content-max);
  margin: 4rem auto 0; border-top: 1px solid var(--site-border);
  padding: 2rem clamp(1.1rem, 3vw, 2.5rem) 3rem;
  color: var(--site-text-muted); font-size: 0.8rem;
}
.footer-inner { display: flex; flex-direction: column; gap: 0.45rem; }
.footer-site { margin: 0; font-weight: 700; color: var(--site-text); font-size: 0.85rem; }
.footer-description { margin: 0; max-width: 60ch; line-height: 1.55; }
.footer-meta { display: flex; flex-wrap: wrap; gap: 0.35rem 0.9rem; margin: 0.25rem 0 0; }
.footer-item { white-space: normal; overflow-wrap: anywhere; }
</style>
