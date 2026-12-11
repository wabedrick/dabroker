import api from '@/lib/axios';
import type { AdminStats, AdminAnalyticsPoint, User, Property, Lodging, ModerationLog, PaginatedResponse } from '@/types';

export interface DeletionRequest {
  public_id: string; target_type: string; target_key: string; target_label: string;
  requested_by: number; reason: string; status: string; created_at: string;
  reviewed_at?: string; decision_reason?: string;
  requester?: { id: number; name: string }; reviewer?: { id: number; name: string };
}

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

  promoteAdmin: (id: number) => api.post(`/admin/users/${id}/promote`),
  requestDeletion: (kind: 'user' | 'property' | 'lodging', targetKey: string, reason: string) =>
    api.post('/admin/deletion-requests', { target_type: kind, target_key: targetKey, reason }),
  deletions: (status: string, page: number) => api.get<{ data: DeletionRequest[]; last_page: number }>('/admin/deletion-requests', { params: { status, page } }),
  decideDeletion: (id: string, status: 'approved' | 'rejected', reason?: string) => api.patch(`/admin/deletion-requests/${id}`, { status, reason }),

  // Properties
  listProperties: (params?: { page?: number; status?: string }) =>
    api.get<PaginatedResponse<Property>>('/admin/properties', { params: { ...params, status: params?.status === 'all' ? undefined : params?.status } }),

  approveProperty: (publicId: string) =>
    api.post(`/admin/properties/${publicId}/approve`),

  rejectProperty: (publicId: string, reason?: string) =>
    api.post(`/admin/properties/${publicId}/reject`, { reason }),

  // Lodgings
  listLodgings: (params?: { page?: number; status?: string }) =>
    api.get<PaginatedResponse<Lodging>>('/admin/lodgings', { params: { ...params, status: params?.status === 'all' ? undefined : params?.status } }),

  approveLodging: (publicId: string) =>
    api.post(`/admin/lodgings/${publicId}/approve`),

  rejectLodging: (publicId: string, reason?: string) =>
    api.post(`/admin/lodgings/${publicId}/reject`, { reason }),

  // Moderation logs
  listLogs: (params?: { page?: number }) =>
    api.get<PaginatedResponse<ModerationLog>>('/admin/moderation-logs', { params }),
};
