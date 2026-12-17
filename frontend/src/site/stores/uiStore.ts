import { defineStore } from 'pinia'
import { ref } from 'vue'
import type { HeadingItem } from '../types'

export const useSiteUiStore = defineStore('site-ui', () => {
  const sidebarOpen = ref(false)
  const searchOpen = ref(false)
  const headings = ref<HeadingItem[]>([])
  const activeHeadingId = ref<string | null>(null)

  function openSidebar(): void {
    sidebarOpen.value = true
  }

  function closeSidebar(): void {
    sidebarOpen.value = false
  }

  function toggleSidebar(): void {
    sidebarOpen.value = !sidebarOpen.value
  }

  function openSearch(): void {
    searchOpen.value = true
    sidebarOpen.value = false
  }

  function closeSearch(): void {
    searchOpen.value = false
  }

  function toggleSearch(): void {
    searchOpen.value = !searchOpen.value
    sidebarOpen.value = false
  }

  function setHeadings(items: HeadingItem[]): void {
    headings.value = items
    if (!items.some((item) => item.id === activeHeadingId.value)) {
      activeHeadingId.value = items[0]?.id ?? null
    }
  }

  function setActiveHeading(id: string | null): void {
    activeHeadingId.value = id
  }

  function closeOverlays(): void {
    sidebarOpen.value = false
    searchOpen.value = false
  }

  return {
    sidebarOpen,
    searchOpen,
    headings,
    activeHeadingId,
    openSidebar,
    closeSidebar,
    toggleSidebar,
    openSearch,
    closeSearch,
    toggleSearch,
    setHeadings,
    setActiveHeading,
    closeOverlays,
  }
})
