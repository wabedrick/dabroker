import { create } from 'zustand';
import { queryClient } from '@/lib/queryClient';
import type { User } from '@/types';

interface AuthStore {
  user: User | null;
  setAuth: (user: User) => void;
  setUser: (user: User) => void;
  logout: () => void;
  isAuthenticated: () => boolean;
  hasRole: (role: string) => boolean;
  hasPermission: (permission: string) => boolean;
  isAdmin: () => boolean;
  isOwner: () => boolean;
  isHost: () => boolean;
}

export const useAuthStore = create<AuthStore>()(
  (set, get) => ({
      user: null,

      setAuth: (user) => set({ user }),
      setUser: (user) => set({ user }),
      logout: () => {
        set({ user: null });
        queryClient.clear();
      },

      isAuthenticated: () => get().user !== null,

      hasRole: (role) => get().user?.roles.includes(role) ?? false,

      hasPermission: (permission) =>
        get().user?.permissions.includes(permission) ?? false,

      isAdmin: () => {
        const roles = get().user?.roles ?? [];
        return roles.includes('admin') || roles.includes('super_admin');
      },

      isOwner: () => {
        const roles = get().user?.roles ?? [];
        return (
          roles.includes('owner') ||
          roles.includes('seller') ||
          roles.includes('host') ||
          roles.includes('admin') ||
          roles.includes('super_admin')
        );
      },

      isHost: () => {
        const roles = get().user?.roles ?? [];
        return (
          roles.includes('host') ||
          roles.includes('admin') ||
          roles.includes('super_admin')
        );
      },
    }),
);
