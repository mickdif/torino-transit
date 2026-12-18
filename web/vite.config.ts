import { svelte } from '@sveltejs/vite-plugin-svelte'
import { defineConfig } from 'vite'

// https://vite.dev/config/
export default defineConfig({
  plugins: [svelte()],
  // MapLibre carica il proprio worker da URL: il pre-bundling di Vite lo rompe in dev.
  optimizeDeps: {
    exclude: ['maplibre-gl'],
  },
})
