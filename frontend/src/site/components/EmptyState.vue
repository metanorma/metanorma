<template>
  <div class="route-state route-empty">
    <p class="state-eyebrow">Empty</p>
    <h1 class="state-title">{{ title }}</h1>
    <p class="state-message">
      This page exists in the site route table but has no view entries yet.
    </p>
  </div>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import type { BundleRoute } from '../types'

const props = defineProps<{
  route?: BundleRoute | null
}>()

const title = computed(() => props.route?.title || 'No content')
</script>

<style scoped>
.route-state { max-width: 40rem; }
.state-eyebrow {
  margin: 0 0 0.4rem; font-size: 0.72rem; font-weight: 700;
  text-transform: uppercase; letter-spacing: 0.09em; color: var(--site-text-muted);
}
.state-title {
  margin: 0 0 0.6rem; font-size: 1.75rem; line-height: 1.2;
  letter-spacing: -0.02em; color: var(--site-text-heading);
}
.state-message { margin: 0; color: var(--site-text-muted); line-height: 1.6; }
</style>
