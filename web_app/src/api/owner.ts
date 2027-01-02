import api from '@/lib/axios';
import type { Organization, OwnerDashboard, PayoutAccount } from '@/types';

/** Laravel sends these lists with the page numbers beside `data`. */
export interface PlainPage<T> { data: T[]; current_page: number; last_page: number }

export const ownerApi = {
  dashboard: () => api.get<{ data: OwnerDashboard }>('/owner/dashboard').then((r) => r.data.data),
  verification: () => api.get<{ owner_verified: boolean; data: { kind: string; status: string }[] }>('/marketplace/verifications').then((r) => r.data),
  payoutAccount: () => api.get<{ data: PayoutAccount | null }>('/marketplace/payout-account').then((r) => r.data.data),
  savePayoutAccount: (account: PayoutAccount) => api.put('/marketplace/payout-account', account),
};

export interface OrganizationMember { user_id: number; name: string; status: 'accepted' | 'pending' }
export interface OrganizationInvitation { id: string; legal_name: string; invited_at?: string }

const organizations = '/marketplace/organizations';
const invitations = '/marketplace/organization-invitations';
export const organizationsApi = {
  list: (page: number) => api.get<PlainPage<Organization>>(organizations, { params: { page } }).then((r) => r.data),
  create: (legalName: string) => api.post(organizations, { legal_name: legalName }),
  members: (id: string, page: number) => api.get<PlainPage<OrganizationMember>>(`${organizations}/${id}/members`, { params: { page } }).then((r) => r.data),
  invite: (id: string, userId: number) => api.post(`${organizations}/${id}/members`, { user_id: userId }),
  removeMember: (id: string, userId: number) => api.delete(`${organizations}/${id}/members/${userId}`),
  invitations: () => api.get<PlainPage<OrganizationInvitation>>(invitations).then((r) => r.data.data),
  answer: (id: string, accept: boolean) => api.post(`${invitations}/${id}/${accept ? 'accept' : 'decline'}`),
};
