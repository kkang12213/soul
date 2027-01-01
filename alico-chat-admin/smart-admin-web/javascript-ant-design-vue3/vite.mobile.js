import vue from '@vitejs/plugin-vue';
import { defineConfig } from 'vite';

export default defineConfig(({ mode }) => ({
  root: 'mobile',
  plugins: [vue()],
  server: {
    host: '127.0.0.1',
    port: 18082,
    strictPort: true,
    proxy: {
      '/api/': {
        target: mode === 'integration' ? 'http://127.0.0.1:39871' : 'http://127.0.0.1:14201',
        rewrite: path => path.slice(4),
      },
    },
  },
}));
