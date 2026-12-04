import api from '@/lib/axios';
import type { Property, PaginatedResponse, PropertyQueryParams } from '@/types';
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
    api.get<Property>(`/properties/${publicId}`),

  aiSearch: (prompt: string) =>
    api.post<PaginatedResponse<Property>>('/properties/ai-search', { prompt }),

  // Owner
  ownerList: (params?: { page?: number; per_page?: number }) =>
    api.get<PaginatedResponse<Property>>('/owner/properties', { params }),

  interestedBuyers: (params?: { page?: number }) =>
    api.get<PaginatedResponse<any>>('/owner/interested-buyers', { params }),

  create: (data: FormData) =>
    api.post<Property>('/owner/properties', data, {
      headers: { 'Content-Type': 'multipart/form-data' },
    }),

  update: (publicId: string, data: FormData) =>
    api.post<Property>(`/owner/properties/${publicId}`, data, {
      headers: { 'Content-Type': 'multipart/form-data' },
      params: { _method: 'PUT' },
    }),

  delete: (publicId: string) =>
    api.delete(`/owner/properties/${publicId}`),

  addMedia: (publicId: string, data: FormData) =>
    api.post(`/owner/properties/${publicId}/media`, data, {
      headers: { 'Content-Type': 'multipart/form-data' },
    }),

  deleteMedia: (publicId: string, mediaId: number) =>
    api.delete(`/owner/properties/${publicId}/media/${mediaId}`),

  // Rooms
  listRooms: (publicId: string) =>
    api.get(`/owner/properties/${publicId}/rooms`),

  createRoom: (publicId: string, data: object) =>
    api.post(`/owner/properties/${publicId}/rooms`, data),

  updateRoom: (publicId: string, roomId: string, data: object) =>
    api.put(`/owner/properties/${publicId}/rooms/${roomId}`, data),

  deleteRoom: (publicId: string, roomId: string) =>
    api.delete(`/owner/properties/${publicId}/rooms/${roomId}`),

  // Favorites
  favoritesList: () =>
    api.get<PaginatedResponse<Property>>('/favorites/properties'),

  addFavorite: (publicId: string) =>
    api.post(`/favorites/properties/${publicId}`),

  removeFavorite: (publicId: string) =>
    api.delete(`/favorites/properties/${publicId}`),

  // Inquiries
  contact: (publicId: string, data: { subject?: string; message: string }) =>
    api.post(`/properties/${publicId}/contact`, data),
};
