import api from '@/lib/axios';
import type { Lodging, LodgingRoom, PaginatedResponse, LodgingQueryParams, Rating } from '@/types';
import { lodgingQuery } from './lodgingQuery';

export const lodgingsApi = {
  list: (params?: LodgingQueryParams) =>
    api.get<PaginatedResponse<Lodging>>('/lodgings', { params: lodgingQuery(params) }),

  show: (publicId: string) =>
    api.get<{ data: Lodging }>(`/lodgings/${publicId}`).then((r) => r.data.data),

  availability: (publicId: string, checkIn: string, checkOut: string, roomId?: string) =>
    api.get<{ available_rooms: number; rooms?: LodgingRoom[] }>(`/lodgings/${publicId}/availability`, {
      params: { check_in: checkIn, check_out: checkOut, ...(roomId ? { lodging_room_id: roomId } : {}) },
    }).then((r) => r.data),

  // Favorites
  favoritesList: (page: number) => api.get<PaginatedResponse<Lodging>>('/favorites/lodgings', { params: { page } }).then((r) => r.data),
  addFavorite: (publicId: string) => api.post(`/favorites/lodgings/${publicId}`),
  removeFavorite: (publicId: string) => api.delete(`/favorites/lodgings/${publicId}`),

  // Host
  hostShow: (publicId: string) =>
    api.get<{ data: Omit<Lodging, 'rooms'> & { max_guests: number; total_rooms: number; rooms?: LodgingRoom[] } }>(`/host/lodgings/${publicId}`),

  saveHost: (publicId: string | undefined, data: Record<string, unknown>) =>
    publicId ? api.put<{ data: { id: string } }>(`/host/lodgings/${publicId}`, data)
      : api.post<{ data: { id: string } }>('/host/lodgings', data),
  hostList: (params?: { page?: number }) =>
    api.get<PaginatedResponse<Lodging>>('/host/lodgings', { params }),

  delete: (publicId: string) =>
    api.delete(`/host/lodgings/${publicId}`),

  /** The upload id makes a repeated upload return the photo already saved. */
  addMedia: (publicId: string, file: File, uploadId: string) => {
    const form = new FormData();
    form.append('file', file);
    form.append('upload_id', uploadId);
    return api.post<{ data: { id: string } }>(`/host/lodgings/${publicId}/media`, form, { headers: { 'Content-Type': 'multipart/form-data' } }).then((r) => r.data.data.id);
  },

  deleteMedia: (publicId: string, mediaId: string) =>
    api.delete(`/host/lodgings/${publicId}/media/${mediaId}`),

  orderMedia: (publicId: string, ids: string[]) => api.put(`/host/lodgings/${publicId}/media/order`, { ids }),

  // Ratings
  ratings: (publicId: string) =>
    api.get<PaginatedResponse<Rating>>('/ratings', { params: { rateable_type: 'lodging', rateable_id: publicId } }),

  submitRating: (publicId: string, rating: number, review: string) =>
    api.post('/ratings', { rateable_type: 'lodging', rateable_id: publicId, rating, ...(review.trim() ? { review: review.trim() } : {}) }),
};
