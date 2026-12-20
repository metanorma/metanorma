/// <reference types="vitest" />
import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'
import { resolve } from 'path'

export default defineConfig({
  plugins: [vue()],
  test: {
    environment: 'happy-dom',
    globals: true,
    exclude: ['e2e/**', 'node_modules/**'],
  },
  build: {
    outDir: 'dist-site',
    emptyOutDir: true,
    lib: {
      entry: resolve(__dirname, 'src/site/main.ts'),
      name: 'MetanormaSiteRuntime',
      fileName: () => 'app.iife.js',
      formats: ['iife'],
    },
    rollupOptions: {
      output: {
        inlineDynamicImports: true,
        assetFileNames: 'app.[ext]',
      },
    },
    minify: 'esbuild',
    cssCodeSplit: false,
    target: 'es2020',
  },
  define: {
    'process.env.NODE_ENV': JSON.stringify('production'),
  },
  resolve: {
    alias: {
      '@': resolve(__dirname, 'src'),
      '@test': resolve(__dirname, 'test'),
    },
  },
})
