import { createApp } from 'vue'
import { createPinia } from 'pinia'
import SiteApp from './SiteApp.vue'
import { useSiteStore } from './stores/siteStore'
import './styles/site.css'

function boot(): void {
  const root = document.getElementById('metanorma-app')
  if (!root) return

  document.documentElement.setAttribute('data-site-runtime', 'metanorma-site-runtime')
  const pinia = createPinia()
  const app = createApp(SiteApp)
  app.use(pinia)

  const site = useSiteStore(pinia)
  const data = root.dataset
  site.configure({
    bundleUrl: data.bundle || 'site-bundle.json',
    startRoute: data.startRoute || undefined,
    basePath: data.basePath || '',
    fallback: data.fallback || undefined,
    contractVersion: data.contractVersion || undefined,
    schemaVersion: data.schemaVersion || undefined,
  })

  app.config.errorHandler = (error, _instance, info) => {
    console.error(`[Metanorma site runtime] ${info}:`, error)
  }

  app.mount(root)
}

if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', boot, { once: true })
} else {
  boot()
}
