import api from '@/lib/axios';
import type { Lodging, PaginatedResponse, LodgingQueryParams, Rating } from '@/types';

export const lodgingsApi = {
  list: (params?: LodgingQueryParams) =>
    api.get<PaginatedResponse<Lodging>>('/lodgings', { params }),

  show: (publicId: string) =>
    api.get<Lodging>(`/lodgings/${publicId}`),

  availability: (publicId: string, checkIn: string, checkOut: string) =>
    api.get<{ available_rooms: number }>(`/lodgings/${publicId}/availability`, {
      params: { check_in: checkIn, check_out: checkOut },
    }),

  // Host
  hostShow: (publicId: string) =>
    api.get<{ data: Omit<Lodging, 'rooms'> & { max_guests: number; total_rooms: number; rooms?: { id: string; name: string; capacity?: number; price: string }[] } }>(`/host/lodgings/${publicId}`),

  saveHost: (publicId: string | undefined, data: Record<string, unknown>) =>
    publicId ? api.put<{ data: { id: string } }>(`/host/lodgings/${publicId}`, data)
      : api.post<{ data: { id: string } }>('/host/lodgings', data),
  hostList: (params?: { page?: number }) =>
    api.get<PaginatedResponse<Lodging>>('/host/lodgings', { params }),

  create: (data: FormData) =>
    api.post<Lodging>('/host/lodgings', data, {
      headers: { 'Content-Type': 'multipart/form-data' },
    }),

  update: (publicId: string, data: FormData) =>
    api.post<Lodging>(`/host/lodgings/${publicId}`, data, {
      headers: { 'Content-Type': 'multipart/form-data' },
      params: { _method: 'PUT' },
    }),

  delete: (publicId: string) =>
    api.delete(`/host/lodgings/${publicId}`),

  addMedia: (publicId: string, data: FormData) =>
    api.post(`/host/lodgings/${publicId}/media`, data, {
      headers: { 'Content-Type': 'multipart/form-data' },
    }),

  deleteMedia: (publicId: string, mediaId: number) =>
    api.delete(`/host/lodgings/${publicId}/media/${mediaId}`),

  // Rooms
  listRooms: (publicId: string, params?: { page?: number }) =>
    api.get(`/host/lodgings/${publicId}/rooms`, { params }),

  createRoom: (publicId: string, data: object) =>
    api.post(`/host/lodgings/${publicId}/rooms`, data),

  updateRoom: (publicId: string, roomId: string, data: object) =>
    api.put(`/host/lodgings/${publicId}/rooms/${roomId}`, data),

  deleteRoom: (publicId: string, roomId: string) =>
    api.delete(`/host/lodgings/${publicId}/rooms/${roomId}`),

  // Availability
  getAvailability: (publicId: string) =>
    api.get(`/host/lodgings/${publicId}/availability`),

  updateAvailability: (publicId: string, data: object) =>
    api.put(`/host/lodgings/${publicId}/availability`, data),

  // Ratings
  ratings: (publicId: string) =>
    api.get<PaginatedResponse<Rating>>('/ratings', { params: { rateable_type: 'lodging', rateable_id: publicId } }),

  submitRating: (data: { lodging_id: number; rating: number; review?: string }) =>
    api.post<Rating>('/ratings', data),
};
