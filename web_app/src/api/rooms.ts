import api from '@/lib/axios';
import type { Room } from '@/types';

export type RoomOwner = 'lodging' | 'property';
export type RoomFields = Pick<Room, 'name' | 'price' | 'currency' | 'room_type' | 'bed_type' | 'capacity' | 'quantity' | 'description' | 'features' | 'is_available'>;

const base = (kind: RoomOwner, listing: string) => `/${kind === 'lodging' ? 'host/lodgings' : 'owner/properties'}/${listing}/rooms`;

/** Rooms work the same way for a lodging and for a property. */
export const roomsApi = {
  list: (kind: RoomOwner, listing: string) =>
    api.get<{ data: Room[] }>(base(kind, listing)).then((r) => r.data.data),
  save: (kind: RoomOwner, listing: string, id: string | undefined, fields: RoomFields) =>
    (id ? api.put<{ data: Room }>(`${base(kind, listing)}/${id}`, fields) : api.post<{ data: Room }>(base(kind, listing), fields)).then((r) => r.data.data),
  remove: (kind: RoomOwner, listing: string, id: string) => api.delete(`${base(kind, listing)}/${id}`),
  addPhoto: (kind: RoomOwner, listing: string, id: string, file: File) => {
    const data = new FormData();
    data.append('file', file);
    return api.post(`${base(kind, listing)}/${id}/media`, data, { headers: { 'Content-Type': 'multipart/form-data' } });
  },
  removePhoto: (kind: RoomOwner, listing: string, id: string, photo: string | number) =>
    api.delete(`${base(kind, listing)}/${id}/media/${photo}`),
};
