import api from '@/lib/axios';
import type { AdminStats, AdminAnalyticsPoint, User, Property, Lodging, ModerationLog, PaginatedResponse } from '@/types';

export const adminApi = {
  stats: () =>
    api.get<AdminStats>('/admin/dashboard/stats'),

  analytics: (days = 30) =>
    api.get<AdminAnalyticsPoint[]>('/admin/dashboard/analytics', { params: { days } }),

  // Users
  listUsers: (params?: { page?: number; search?: string }) =>
    api.get<PaginatedResponse<User>>('/admin/users', { params }),

  showUser: (id: number) =>
    api.get<User>(`/admin/users/${id}`),

  updateUser: (id: number, data: Partial<User>) =>
    api.put<User>(`/admin/users/${id}`, data),

  banUser: (id: number) =>
    api.post(`/admin/users/${id}/ban`),

  activateUser: (id: number) =>
    api.post(`/admin/users/${id}/activate`),

  deleteUser: (id: number) =>
    api.delete(`/admin/users/${id}`),

  // Properties
  listProperties: (params?: { page?: number; status?: string }) =>
    api.get<PaginatedResponse<Property>>('/admin/properties', { params }),

  approveProperty: (publicId: string) =>
    api.post(`/admin/properties/${publicId}/approve`),

  rejectProperty: (publicId: string, reason?: string) =>
    api.post(`/admin/properties/${publicId}/reject`, { reason }),

  // Lodgings
  listLodgings: (params?: { page?: number; status?: string }) =>
    api.get<PaginatedResponse<Lodging>>('/admin/lodgings', { params }),

  approveLodging: (publicId: string) =>
    api.post(`/admin/lodgings/${publicId}/approve`),

  rejectLodging: (publicId: string, reason?: string) =>
    api.post(`/admin/lodgings/${publicId}/reject`, { reason }),

  // Moderation logs
  listLogs: (params?: { page?: number }) =>
    api.get<PaginatedResponse<ModerationLog>>('/admin/moderation-logs', { params }),
};
