import react from '@vitejs/plugin-react';
import { defineConfig } from 'vite';

// Local development only: Vite forwards /api/* to each service.
// In Kubernetes, nginx (or the Ingress) does the same routing.
const target = (port) => ({ target: `http://localhost:${port}`, changeOrigin: true });

export default defineConfig({
  plugins: [react()],
  server: {
    port: 5173,
    proxy: {
      '/api/auth': target(8001),
      '/api/members': target(8001),
      '/api/plans': target(8002),
      '/api/subscriptions': target(8002),
      '/api/classes': target(8003),
      '/api/notifications': target(8004),
    },
  },
});
