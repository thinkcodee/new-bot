/// <reference types="vite/client" />
import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'

// Vite 会把 process.env 中的 VITE_* 变量注入 import.meta.env
process.env.VITE_UGNAS = 'true'

/** UGOS 原生应用前端构建：输出静态资源到 rootfs_common/www，供 UGOS Web 服务器伺服。 */
export default defineConfig({
  base: './',
  plugins: [react(), tailwindcss()],
  optimizeDeps: { entries: ['index.html'] },
  build: {
    outDir: 'ugnas/rootfs_common/www',
    emptyOutDir: true,
    sourcemap: false,
  },
})
