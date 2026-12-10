import { create } from 'zustand';
import { createJSONStorage, persist } from 'zustand/middleware';

type Theme = 'light' | 'dark';
interface ThemeStore {
  theme: Theme;
  setTheme: (theme: Theme) => void;
  toggleTheme: () => void;
}

function applyTheme(theme: Theme) {
  if (typeof document !== 'undefined') {
    document.documentElement.setAttribute('data-theme', theme);
    document.documentElement.style.colorScheme = theme;
  }
}

export const useThemeStore = create<ThemeStore>()(persist(
  (set, get) => ({
    theme: 'light',
    setTheme: (theme) => { applyTheme(theme); set({ theme }); },
    toggleTheme: () => {
      const theme = get().theme === 'light' ? 'dark' : 'light';
      applyTheme(theme);
      set({ theme });
    },
  }),
  {
    name: 'dabroker-theme',
    storage: createJSONStorage(() => localStorage),
    partialize: (state) => ({ theme: state.theme }),
    merge: (saved, current) => ({
      ...current,
      theme: (saved as { theme?: unknown } | undefined)?.theme === 'dark' ? 'dark' : 'light',
    }),
    onRehydrateStorage: () => (state) => { if (state) applyTheme(state.theme); },
  },
));
