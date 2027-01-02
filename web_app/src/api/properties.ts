import api from '@/lib/axios';
import type { InterestedBuyer, Property, PaginatedResponse, PropertyQueryParams } from '@/types';
import { propertyQuery } from './propertyQuery';

export const propertiesApi = {
  list: (params?: PropertyQueryParams) =>
    api.get<PaginatedResponse<Property>>('/properties', { params: propertyQuery(params) }),

  promoted: async (params?: PropertyQueryParams) => {
    const first = await api.get<{ data: Property[] }>('/properties/promoted', { params: { ...propertyQuery(params), placement: 'homepage' } });
    if (first.data.data.length) return first;
    return api.get<{ data: Property[] }>('/properties/promoted', { params: { ...propertyQuery(params), placement: 'featured' } });
  },

  show: (publicId: string) =>
    api.get<{ data: Property; similar_properties?: Property[] }>(`/properties/${publicId}`)
      .then(({ data }): Property => ({ ...data.data, similar_properties: data.similar_properties })),

  aiSearch: (prompt: string) =>
    api.post<PaginatedResponse<Property>>('/properties/ai-search', { prompt }),

  // Owner
  ownerList: (params?: { page?: number; per_page?: number }) =>
    api.get<PaginatedResponse<Property>>('/owner/properties', { params }),

  interestedBuyers: (params?: { page?: number }) =>
    api.get<PaginatedResponse<InterestedBuyer>>('/owner/interested-buyers', { params }),

  save: (publicId: string | undefined, data: FormData) =>
    api.post<{ data: Property }>(publicId ? `/owner/properties/${publicId}` : '/owner/properties', data, {
      headers: { 'Content-Type': 'multipart/form-data' }, params: publicId ? { _method: 'PUT' } : undefined,
    }).then((r) => r.data.data),

  delete: (publicId: string) =>
    api.delete(`/owner/properties/${publicId}`),

  /** The upload id makes a repeated upload return the photo already saved. */
  addMedia: (publicId: string, file: File, uploadId: string) => {
    const form = new FormData();
    form.append('file', file);
    form.append('upload_id', uploadId);
    return api.post<{ data: { id: string } }>(`/owner/properties/${publicId}/media`, form, { headers: { 'Content-Type': 'multipart/form-data' } }).then((r) => r.data.data.id);
  },

  deleteMedia: (publicId: string, mediaId: string) =>
    api.delete(`/owner/properties/${publicId}/media/${mediaId}`),

  orderMedia: (publicId: string, ids: string[]) => api.put(`/owner/properties/${publicId}/media/order`, { ids }),

  // Favorites
  favoritesList: (page: number) =>
    api.get<PaginatedResponse<Property>>('/favorites/properties', { params: { page } }).then((r) => r.data),

  addFavorite: (publicId: string) =>
    api.post(`/favorites/properties/${publicId}`),

  removeFavorite: (publicId: string) =>
    api.delete(`/favorites/properties/${publicId}`),

  // Inquiries
  contact: (publicId: string, data: { message: string }) =>
    api.post<{ data?: { public_id?: string } }>(`/properties/${publicId}/contact`, data),
};
