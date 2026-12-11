import api from '@/lib/axios';
import type { Auction } from '@/types';

export const auctionsApi = {
  list: (params?: { page?: number; status?: 'all' | 'live' | 'upcoming' | 'ended' }) =>
    api.get<{ data: Auction[]; current_page: number; last_page: number }>('/auctions', { params }),

  show: (publicId: string) =>
    api.get<Auction>(`/auctions/${publicId}`),

  create: (data: { property_id: string; starting_price: number; start_time: string; end_time: string; reserve_price?: number }) =>
    api.post<Auction>('/auctions', data),

  placeBid: (publicId: string, amount: number) =>
    api.post(`/auctions/${publicId}/bid`, { amount }),
};
