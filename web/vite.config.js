import { svelte } from '@sveltejs/vite-plugin-svelte'
import tailwindcss from '@tailwindcss/vite'
import { defineConfig } from 'vite'

export default defineConfig({
  plugins: [tailwindcss(), svelte()],
  resolve: { alias: { $lib: new URL('./src/lib', import.meta.url).pathname } },
  // The Go server embeds this folder.
  build: { outDir: '../server/web', emptyOutDir: true },
  server: { proxy: { '/api': 'http://localhost:8080' } },
})
