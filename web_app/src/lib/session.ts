import { useQuery } from '@tanstack/react-query';
import { useLocation, useNavigate } from 'react-router-dom';
import toast from 'react-hot-toast';
import { authApi } from '@/api/auth';
import { notificationsApi } from '@/api/inquiries';
import { signInPath } from '@/lib/returnPath';
import { useAuthStore } from '@/store/authStore';

export function useCounters() {
  const signedIn = useAuthStore((state) => state.user !== null);
  return useQuery({ queryKey: ['notif-counters'], queryFn: notificationsApi.getCounters, enabled: signedIn, refetchInterval: 30_000 }).data;
}

export function useSignOut() {
  const navigate = useNavigate();
  const logout = useAuthStore((state) => state.logout);
  return async () => {
    try {
      await authApi.logout();
    } catch {
      toast.error('Could not sign out. Please try again.');
      return;
    }
    logout();
    navigate('/auth/login');
  };
}

/** Runs an action for signed-in people; others sign in first and come back to this page. */
export function useRequireSignIn() {
  const navigate = useNavigate();
  const { pathname, search } = useLocation();
  const signedIn = useAuthStore((state) => state.user !== null);
  return (action: () => void) => (signedIn ? action() : navigate(signInPath(pathname + search)));
}
