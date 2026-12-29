import api from '@/lib/axios';
import type { ReportReason, ReportType } from '@/lib/reporting';

export interface PolicyStatus {
  version: string;
  accepted: boolean;
  support_email: string | null;
  links: { terms: string; guidelines: string; privacy: string; refunds: string; support: string; delete_account: string };
}

export interface BlockedPerson { user_id: number; name: string; avatar: string; blocked_at: string | null }

export interface ContentReport {
  public_id: string;
  subject_type: ReportType;
  reason: string;
  details: string | null;
  status: 'pending' | 'under_review' | 'resolved' | 'dismissed';
  action_taken: string | null;
  resolution: string | null;
  content: { title?: string | null; text?: string | null; public_id?: string | null; image_url?: string | null };
  reporter: string | null;
  author: { id: number; name: string; status: string; reports: number } | null;
  reviewer: string | null;
  created_at: string | null;
}

export const safetyApi = {
  policies: () => api.get<{ data: PolicyStatus }>('/policies').then((r) => r.data.data),

  acceptPolicies: async () => {
    const { version } = await safetyApi.policies();
    await api.post('/policies/accept', { version });
  },

  report: (type: ReportType, id: string | number, reason: ReportReason, details: string) =>
    api.post<{ message: string }>('/reports', {
      type, id: String(id), reason, ...(details.trim() ? { details: details.trim() } : {}),
    }).then((r) => r.data.message),

  blocks: (page: number) =>
    api.get<{ data: BlockedPerson[]; last_page: number }>('/blocks', { params: { page } }).then((r) => r.data),
  block: (userId: number) => api.post('/blocks', { user_id: userId }),
  unblock: (userId: number) => api.delete(`/blocks/${userId}`),

  deletionStatus: () =>
    api.get<{ data: { can_delete: boolean; blockers: string[]; retention_years: number } }>('/account/deletion')
      .then((r) => r.data.data),
  deleteAccount: (password: string) => api.post('/account/deletion', { password, confirmed: true }),

  reports: (view: 'open' | 'closed', page: number) =>
    api.get<{ data: ContentReport[]; last_page: number }>('/admin/moderation/reports', { params: { view, page } })
      .then((r) => r.data),
  review: (id: string, body: { status: string; action: string; resolution?: string }) =>
    api.patch(`/admin/moderation/reports/${id}`, body),
};
