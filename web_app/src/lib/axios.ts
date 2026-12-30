import axios from 'axios';
import { apiOrigin } from '@/lib/apiAddress';
import { retryAfterAgreement } from '@/lib/policyPrompt';
import { useAuthStore } from '@/store/authStore';

const api = axios.create({
  baseURL: `${apiOrigin}/api/v1`,
  headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
  timeout: 30000,
  withCredentials: true,
  withXSRFToken: true,
});

api.interceptors.response.use(
  (response) => response,
  async (error) => {
    const retried = await retryAfterAgreement(error, (config) => api.request(config));
    if (retried) return retried.response;
    if (error.response?.status === 401 && useAuthStore.getState().isAuthenticated()) {
      useAuthStore.getState().logout();
      window.location.assign('/auth/login');
    }
    return Promise.reject(error);
  },
);

export default api;
