<template>
  <span class="highlight-text">
    <template v-for="(part, index) in parts" :key="index">
      <mark v-if="part.match" class="search-match">{{ part.text }}</mark>
      <template v-else>{{ part.text }}</template>
    </template>
  </span>
</template>

<script setup lang="ts">
import { computed } from 'vue'
import { normalizeSearchText, splitHighlight } from '../utils/search'

const props = defineProps<{
  text?: string | null
  tokens: string[]
}>()

const parts = computed(() => {
  if (!props.text) return []
  // splitHighlight operates on original casing; normalize tokens to the same
  // lower-cased form it lowers text to.
  const lowered = props.tokens.map((token) => normalizeSearchText(token))
  return splitHighlight(props.text, lowered)
})
</script>
