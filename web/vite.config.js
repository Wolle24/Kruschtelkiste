import { svelte } from '@sveltejs/vite-plugin-svelte'
import { defineConfig } from 'vite'

export default defineConfig({
  plugins: [svelte()],
  // The Go server embeds this folder.
  build: { outDir: '../server/web', emptyOutDir: true },
  server: { proxy: { '/api': 'http://localhost:8080' } },
})
