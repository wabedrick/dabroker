import api from '@/lib/axios';
import type { User, LoginRequest, RegisterRequest, OtpVerifyRequest } from '@/types';

async function authPost<T>(path: string, data?: unknown) {
  await api.get('/sanctum/csrf-cookie', { baseURL: '/' });
  return api.post<T>(path, data, { headers: { 'X-Broker-Client': 'web' } });
}

export const authApi = {
  login: (data: LoginRequest) =>
    authPost<{ data: { user: User } }>('/auth/login', data),

  register: (data: RegisterRequest) =>
    authPost<{ message: string; data: Pick<User, 'phone'> & { status: string } }>('/auth/register', data),

  verifyOtp: (data: OtpVerifyRequest) =>
    authPost<{ data: User }>('/auth/verify-otp', data),

  resendOtp: (identifier: string) =>
    authPost<{ message: string }>('/auth/resend-otp', { identifier }),

  forgotPassword: (identifier: string) =>
    authPost<{ message: string }>('/auth/password/forgot', { identifier }),

  resetPassword: (data: { identifier: string; otp: string; password: string; password_confirmation: string }) =>
    authPost<{ message: string }>('/auth/password/reset', data),

  logout: () => authPost('/auth/logout'),

  me: () => api.get<{ data: User }>('/profile').then(({ data }) => ({ data: data.data })),

  updateProfile: (data: Partial<User> & { password?: string; password_confirmation?: string }) =>
    api.put<{ data: User }>('/profile', data).then(({ data: body }) => ({ data: body.data })),
};
