import api from '@/lib/axios';
import type { AppNotification, Inquiry, PaginatedResponse, NotificationCounters, NotificationPreferences } from '@/types';

export const inquiriesApi = {
  /** Every conversation this account takes part in, as buyer or as owner. */
  list: (params?: { page?: number }) =>
    api.get<PaginatedResponse<Inquiry>>('/inquiries', { params }),

  show: (publicId: string) =>
    api.get<{ data: Inquiry }>(`/inquiries/${publicId}`),

  sendMessage: (publicId: string, message: string) =>
    api.post(`/inquiries/${publicId}/messages`, { message }),

  markRead: (publicId: string) =>
    api.post(`/inquiries/${publicId}/read`),
};

export const notificationsApi = {
  list: (page: number) =>
    api.get<PaginatedResponse<AppNotification>>('/notifications', { params: { page } }).then((r) => r.data),
  read: (id: string) => api.post(`/notifications/${id}/read`),
  readAll: () => api.post('/notifications/read-all'),

  getCounters: () =>
    api.get<{ data: NotificationCounters }>('/notifications/counters').then((r) => r.data.data),

  getPreferences: () =>
    api.get<{ data: NotificationPreferences }>('/notifications/preferences').then((r) => r.data.data),

  updatePreferences: (data: Partial<NotificationPreferences>) =>
    api.put<{ data: NotificationPreferences }>('/notifications/preferences', data).then((r) => r.data.data),

  acknowledgeFavorites: () =>
    api.post('/notifications/favorites/acknowledge'),
};
