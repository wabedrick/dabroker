import { useQuery } from '@tanstack/react-query';
import api from '@/lib/axios';

export interface Features { online_payments: boolean; digital_purchases: boolean }

const off: Features = { online_payments: false, digital_purchases: false };

/** What the server has switched on. Everything counts as off until it says otherwise. */
export function useFeatures(): Features {
  const { data } = useQuery({
    queryKey: ['features'],
    queryFn: () => api.get<{ data: Features }>('/features').then((r) => r.data.data),
    staleTime: 10 * 60 * 1000,
  });
  return data ?? off;
}
