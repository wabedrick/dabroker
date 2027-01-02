import api from '@/lib/axios';
import { apiOrigin } from '@/lib/apiAddress';
import type { User, LoginRequest, RegisterRequest, OtpVerifyRequest, ProfileUpdate } from '@/types';

async function authPost<T>(path: string, data?: unknown) {
  await api.get('/sanctum/csrf-cookie', { baseURL: `${apiOrigin}/` });
  return api.post<T>(path, data, { headers: { 'X-Broker-Client': 'web' } });
}

export const authApi = {
  login: (data: LoginRequest) =>
    authPost<{ data: { user: User } }>('/auth/login', data),

  register: (data: RegisterRequest) =>
    authPost<{ message: string; data: Pick<User, 'email'> & { status: string } }>('/auth/register', data),

  verifyOtp: (data: OtpVerifyRequest) =>
    authPost<{ data: User }>('/auth/email/verify', data),

  resendOtp: (identifier: string, purpose: OtpVerifyRequest['purpose']) =>
    authPost<{ message: string }>('/auth/email/resend', { identifier, purpose }),

  forgotPassword: (identifier: string) =>
    authPost<{ message: string }>('/auth/password/forgot', { identifier }),

  resetPassword: (data: { identifier: string; otp: string; password: string; password_confirmation: string }) =>
    authPost<{ message: string }>('/auth/password/reset', data),

  logout: () => authPost('/auth/logout'),

  addCapability: (capability: 'seller' | 'host' | 'professional') =>
    api.post('/marketplace/owner-capabilities', { capability }),

  me: () => api.get<{ data: User }>('/profile').then(({ data }) => ({ data: data.data })),

  updatePhoto: (file: File) => {
    const data = new FormData();
    data.append('file', file);
    return api.post<{ data: User }>('/profile/photo', data, { headers: { 'Content-Type': 'multipart/form-data' } }).then((r) => r.data.data);
  },
  removePhoto: () => api.delete<{ data: User }>('/profile/photo').then((r) => r.data.data),

  updateProfile: (data: ProfileUpdate) =>
    api.put<{ data: User }>('/profile', data).then(({ data: body }) => ({ data: body.data })),
};
