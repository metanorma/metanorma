<template>
  <div class="route-state route-error" role="alert">
    <p class="state-eyebrow">Error</p>
    <h1 class="state-title">{{ title || 'Unable to load site' }}</h1>
    <p v-if="message" class="state-message">{{ message }}</p>
    <ul v-if="diagnostics && diagnostics.length > 0" class="diagnostic-list">
      <li v-for="diagnostic in diagnostics" :key="`${diagnostic.code}-${diagnostic.field}`" class="diagnostic-item">
        <code class="diagnostic-code">{{ diagnostic.code }}</code>
        <span class="diagnostic-message">{{ diagnostic.message }}</span>
        <span v-if="diagnostic.expected || diagnostic.actual" class="diagnostic-detail">
          Expected {{ diagnostic.expected ?? '—' }}, received {{ diagnostic.actual ?? '—' }}
        </span>
      </li>
    </ul>
    <button type="button" class="state-button" @click="$emit('retry')">
      {{ retryLabel || 'Try again' }}
    </button>
  </div>
</template>

<script setup lang="ts">
import type { CompatibilityDiagnostic } from '../types'

defineProps<{
  title?: string
  message?: string | null
  diagnostics?: CompatibilityDiagnostic[]
  retryLabel?: string
}>()

defineEmits<{ retry: [] }>()
</script>

<style scoped>
.route-state { max-width: 44rem; }
.state-eyebrow {
  margin: 0 0 0.4rem; font-size: 0.72rem; font-weight: 700;
  text-transform: uppercase; letter-spacing: 0.09em; color: var(--site-danger);
}
.state-title {
  margin: 0 0 0.6rem; font-size: 1.75rem; line-height: 1.2;
  letter-spacing: -0.02em; color: var(--site-text-heading);
}
.state-message { margin: 0 0 1rem; color: var(--site-text-muted); line-height: 1.6; }
.diagnostic-list {
  list-style: none; margin: 0 0 1.25rem; padding: 0.75rem 0.9rem;
  border: 1px solid var(--site-border); border-radius: 10px;
  background: var(--site-surface);
  display: flex; flex-direction: column; gap: 0.55rem;
  font-size: 0.82rem;
}
.diagnostic-item { display: flex; flex-wrap: wrap; align-items: baseline; gap: 0.4rem; }
.diagnostic-code {
  font-family: var(--site-font-mono); font-size: 0.72rem;
  color: var(--site-danger); background: var(--site-danger-soft);
  padding: 0.1rem 0.35rem; border-radius: 5px;
}
.diagnostic-message { color: var(--site-text); }
.diagnostic-detail { color: var(--site-text-muted); font-size: 0.76rem; }
.state-button {
  padding: 0.55rem 1rem; border-radius: 9px; border: 1px solid transparent;
  background: var(--site-accent); color: var(--site-on-accent);
  font: inherit; font-size: 0.85rem; font-weight: 600; cursor: pointer;
}
.state-button:hover { filter: brightness(1.05); }
.state-button:focus-visible { outline: 2px solid var(--site-accent); outline-offset: 2px; }
</style>
