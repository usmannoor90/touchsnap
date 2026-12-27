import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

// Builds into docs/, which GitHub Pages serves as it is. Pictures and videos stay in docs/.
export default defineConfig({
  base: './',
  publicDir: '../docs',
  plugins: [react()],
  build: { outDir: '../docs', emptyOutDir: false, copyPublicDir: false, assetsDir: 'app', modulePreload: { polyfill: false }, chunkSizeWarningLimit: 800 },
});
