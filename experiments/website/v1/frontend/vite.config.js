import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'

// In development the API runs on port 8001; /api calls are proxied to it.
// In production nginx serves the built files and proxies /api to the backend.
export default defineConfig({
  plugins: [react(), tailwindcss()],
  server: {
    port: 5173,
    proxy: {
      '/api': process.env.VITE_PROXY_TARGET || 'http://localhost:8001',
      '/ws': { target: process.env.VITE_PROXY_TARGET || 'http://localhost:8001', ws: true },
    },
  },
})
