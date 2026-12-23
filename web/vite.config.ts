import { svelte } from '@sveltejs/vite-plugin-svelte'
import { defineConfig, type Plugin } from 'vite'
import { delaysResponse } from './worker/delays.ts'
import { vehiclesResponse } from './worker/vehicles.ts'

// In locale fa la parte del Worker di Cloudflare.
const localApi: Plugin = {
  name: 'api-locale',
  configureServer(server) {
    const api = { '/api/vehicles': vehiclesResponse, '/api/delays': delaysResponse }
    for (const [path, handler] of Object.entries(api)) {
      server.middlewares.use(path, async (_req, res) => {
        const response = await handler()
        res.statusCode = response.status
        response.headers.forEach((value, key) => res.setHeader(key, value))
        res.end(await response.text())
      })
    }
  },
}

// https://vite.dev/config/
export default defineConfig({
  plugins: [svelte(), localApi],
  // MapLibre carica il proprio worker da URL: il pre-bundling di Vite lo rompe in dev.
  optimizeDeps: {
    exclude: ['maplibre-gl'],
  },
})
