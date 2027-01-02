import api from '@/lib/axios';
import type { Booking, PaginatedResponse } from '@/types';
import type { bookingRequest } from '@/lib/booking';

const one = (response: { data: { data: Booking } }) => response.data.data;

export const bookingsApi = {
  // Guest
  list: (params?: { page?: number }) =>
    api.get<PaginatedResponse<Booking>>('/bookings', { params }),

  show: (publicId: string) => api.get<{ data: Booking }>(`/bookings/${publicId}`),

  create: (data: ReturnType<typeof bookingRequest>) => api.post<{ data: Booking }>('/bookings', data).then(one),

  cancel: (publicId: string, reason?: string) =>
    api.put<Booking>(`/bookings/${publicId}`, { status: 'cancelled', reason }),

  /** The conversation that belongs to this booking. */
  conversation: (publicId: string) =>
    api.get<{ data: { public_id: string } }>(`/bookings/${publicId}/inquiry`).then((r) => r.data.data.public_id),

  /** Opens the payment page, or returns null when the booking is already paid. */
  pay: (publicId: string) =>
    api.post<{ data: { checkout_url?: string | null } }>(`/bookings/${publicId}/payment`).then((r) => r.data.data.checkout_url ?? null),
  verifyPayment: (publicId: string) => api.post(`/bookings/${publicId}/payment/verify`),
  confirmArrival: (publicId: string) => api.post(`/bookings/${publicId}/arrival`),
  reportProblem: (publicId: string, problem: string) => api.post(`/bookings/${publicId}/problem`, { problem }),

  // Host
  hostList: (params?: { page?: number }) =>
    api.get<PaginatedResponse<Booking>>('/host/bookings', { params }),

  approve: (publicId: string) =>
    api.post<Booking>(`/host/bookings/${publicId}/approve`),

  reject: ({ publicId, reason }: { publicId: string; reason: string }) =>
    api.post<Booking>(`/host/bookings/${publicId}/reject`, { reason }),
};
