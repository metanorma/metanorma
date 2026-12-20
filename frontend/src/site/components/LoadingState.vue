<template>
  <div class="route-state route-loading" role="status" aria-live="polite">
    <p class="loading-label">{{ label }}</p>
    <div class="skeleton" aria-hidden="true">
      <div class="skeleton-line skeleton-kicker"></div>
      <div class="skeleton-line skeleton-title"></div>
      <div class="skeleton-line skeleton-text"></div>
      <div class="skeleton-line skeleton-text short"></div>
      <div class="skeleton-line skeleton-text"></div>
    </div>
  </div>
</template>

<script setup lang="ts">
withDefaults(
  defineProps<{
    label?: string
  }>(),
  { label: 'Loading page…' },
)
</script>

<style scoped>
.route-state { padding: 0.5rem 0 2rem; }
.loading-label {
  margin: 0 0 1.25rem; font-size: 0.75rem; font-weight: 600;
  text-transform: uppercase; letter-spacing: 0.09em; color: var(--site-text-muted);
}
.skeleton { display: flex; flex-direction: column; gap: 0.75rem; }
.skeleton-line {
  height: 14px; border-radius: 7px;
  background: linear-gradient(90deg, var(--site-surface-2), var(--site-surface-3), var(--site-surface-2));
  background-size: 200% 100%;
  animation: skeleton-shimmer 1.4s ease-in-out infinite;
}
.skeleton-kicker { width: 5rem; height: 10px; }
.skeleton-title { width: 55%; height: 30px; margin-bottom: 0.75rem; }
.skeleton-text { width: 100%; }
.skeleton-text.short { width: 72%; }
@keyframes skeleton-shimmer {
  0% { background-position: 200% 0; }
  100% { background-position: -200% 0; }
}
@media (prefers-reduced-motion: reduce) {
  .skeleton-line { animation: none; }
}
</style>
