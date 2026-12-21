import api from '@/lib/axios';
import type { Booking, PaginatedResponse } from '@/types';

export const bookingsApi = {
  // Guest
  list: (params?: { page?: number; status?: string }) =>
    api.get<PaginatedResponse<Booking>>('/bookings', { params }),

  show: (publicId: string) =>
    api.get<{ data: Booking }>(`/bookings/${publicId}`),

  create: (data: {
    lodging_id: number;
    room_id?: number;
    check_in: string;
    check_out: string;
    guests?: number;
    notes?: string;
  }) => api.post<Booking>('/bookings', data),

  cancel: (publicId: string, reason?: string) =>
    api.put<Booking>(`/bookings/${publicId}`, { status: 'cancelled', reason }),

  getInquiry: (publicId: string) =>
    api.get(`/bookings/${publicId}/inquiry`),

  // Host
  hostList: (params?: { page?: number; status?: string }) =>
    api.get<PaginatedResponse<Booking>>('/host/bookings', { params }),

  approve: (publicId: string) =>
    api.post<Booking>(`/host/bookings/${publicId}/approve`),

  reject: ({ publicId, reason }: { publicId: string; reason: string }) =>
    api.post<Booking>(`/host/bookings/${publicId}/reject`, { reason }),
};
