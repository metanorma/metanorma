<template>
  <footer class="site-footer" role="contentinfo">
    <div class="footer-inner">
      <div class="footer-brand">
        <img
          v-if="branding.logoSrc"
          class="footer-logo"
          :src="branding.logoSrc"
          :alt="branding.logoAlt"
          loading="lazy"
        />
        <div class="footer-brand-text">
          <p class="footer-site">
            <a v-if="branding.url" :href="branding.url" rel="noopener">{{ branding.name }}</a>
            <template v-else>{{ branding.name }}</template>
          </p>
          <p v-if="branding.tagline" class="footer-tagline">{{ branding.tagline }}</p>
          <p v-if="branding.publisher" class="footer-publisher">Published by {{ branding.publisher }}</p>
        </div>
      </div>
      <p v-if="branding.description" class="footer-description">
        {{ branding.description }}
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
import { computed } from 'vue'
import { useSiteStore } from '../stores/siteStore'
import { useThemeStore } from '../stores/themeStore'

const site = useSiteStore()
const theme = useThemeStore()
const branding = computed(() => theme.branding)
</script>

<style scoped>
.site-footer {
  width: 100%; max-width: var(--site-content-max);
  margin: 4rem auto 0; border-top: 1px solid var(--site-border);
  padding: 2rem clamp(1.1rem, 3vw, 2.5rem) 3rem;
  color: var(--site-text-muted); font-size: 0.8rem;
}
.footer-inner { display: flex; flex-direction: column; gap: 0.55rem; }
.footer-brand { display: flex; align-items: flex-start; gap: 0.7rem; }
.footer-logo { height: 1.9rem; width: auto; max-width: 8rem; object-fit: contain; }
.footer-brand-text { display: flex; flex-direction: column; gap: 0.1rem; min-width: 0; }
.footer-site { margin: 0; font-weight: 700; color: var(--site-text); font-size: 0.85rem; }
.footer-site a { color: inherit; text-decoration: none; }
.footer-site a:hover { color: var(--site-accent); text-decoration: underline; }
.footer-tagline { margin: 0; color: var(--site-text-muted); }
.footer-publisher { margin: 0; color: var(--site-text-subtle); font-size: 0.75rem; }
.footer-description { margin: 0; max-width: 60ch; line-height: 1.55; }
.footer-meta { display: flex; flex-wrap: wrap; gap: 0.35rem 0.9rem; margin: 0.25rem 0 0; }
.footer-item { white-space: normal; overflow-wrap: anywhere; }
</style>
