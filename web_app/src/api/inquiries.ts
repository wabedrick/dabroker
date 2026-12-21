import api from '@/lib/axios';
import type { Inquiry, PaginatedResponse, NotificationCounters, NotificationPreferences } from '@/types';

export const inquiriesApi = {
  // Buyer
  list: (params?: { page?: number }) =>
    api.get<PaginatedResponse<Inquiry>>('/inquiries', { params }),

  show: (publicId: string) =>
    api.get<{ data: Inquiry }>(`/inquiries/${publicId}`),

  sendMessage: (publicId: string, message: string) =>
    api.post(`/inquiries/${publicId}/messages`, { message }),

  markRead: (publicId: string) =>
    api.post(`/inquiries/${publicId}/read`),

  // Owner
  ownerList: (params?: { page?: number }) =>
    api.get<PaginatedResponse<Inquiry>>('/owner/inquiries', { params }),

  ownerShow: (publicId: string) =>
    api.get<Inquiry>(`/owner/inquiries/${publicId}`),

  ownerMarkRead: (publicId: string) =>
    api.post(`/owner/inquiries/${publicId}/read`),
};

export const notificationsApi = {
  getCounters: () =>
    api.get<NotificationCounters>('/notifications/counters'),

  getPreferences: () =>
    api.get<NotificationPreferences>('/notifications/preferences'),

  updatePreferences: (data: Partial<NotificationPreferences>) =>
    api.put<NotificationPreferences>('/notifications/preferences', data),

  acknowledgeFavorites: () =>
    api.post('/notifications/favorites/acknowledge'),
};
