import React from 'react';
import ReactDOM from 'react-dom/client';
import { QueryClientProvider } from '@tanstack/react-query';
import { ReactQueryDevtools } from '@tanstack/react-query-devtools';
import { queryClient } from '@/lib/queryClient';
import { useThemeStore } from '@/store/themeStore';
import { authApi } from '@/api/auth';
import { useAuthStore } from '@/store/authStore';
import AppRouter from '@/routes';
import 'leaflet/dist/leaflet.css';
import '@/styles/globals.css';
import '@/styles/components.css';

// Apply the saved appearance when the app mounts.
function ThemeInitializer() {
  const theme = useThemeStore((s) => s.theme);
  React.useEffect(() => {
    document.documentElement.setAttribute('data-theme', theme);
    document.documentElement.style.colorScheme = theme;
  }, [theme]);
  return null;
}

async function startApp() {
  try {
    localStorage.removeItem('dabroker-auth');
  } catch {
    // Storage may be disabled.
  }
  try {
    const { data } = await authApi.me();
    useAuthStore.getState().setUser(data);
  } catch {
    // Public browsing remains available without a session.
  }
  ReactDOM.createRoot(document.getElementById('root')!).render(
    <React.StrictMode>
      <QueryClientProvider client={queryClient}>
        <ThemeInitializer />
        <AppRouter />
        {import.meta.env.DEV && <ReactQueryDevtools initialIsOpen={false} />}
      </QueryClientProvider>
    </React.StrictMode>,
  );
}

void startApp();
