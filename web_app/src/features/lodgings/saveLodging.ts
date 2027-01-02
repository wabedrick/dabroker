export interface HostRoom {
  id?: string;
  name: string;
  capacity: string;
  price: string;
}

// Keep confirmed progress so a failed room or photo can be retried without
// creating another listing or another room.
export interface SaveProgress {
  id?: string;
  roomIds: Map<HostRoom, string>;
  removed: Set<string>;
}

interface SaveApi {
  save: (id: string | undefined, data: Record<string, unknown>) => Promise<string>;
  photos: (id: string) => Promise<void>;
  room: (id: string, roomId: string | undefined, data: { name: string; capacity: number; price: string; currency: string }) => Promise<string>;
  removeRoom: (id: string, roomId: string) => Promise<void>;
}

export async function saveLodging(
  api: SaveApi, progress: SaveProgress, data: Record<string, unknown>,
  rooms: HostRoom[], removedRooms: string[],
) {
  progress.id = await api.save(progress.id, data);
  await api.photos(progress.id);
  for (const room of rooms) {
    const roomId = room.id ?? progress.roomIds.get(room);
    const saved = await api.room(progress.id, roomId, {
      name: room.name.trim(), capacity: Number(room.capacity),
      price: room.price, currency: String(data.currency),
    });
    room.id = saved;
    progress.roomIds.set(room, saved);
  }
  for (const roomId of removedRooms) {
    if (progress.removed.has(roomId)) continue;
    await api.removeRoom(progress.id, roomId);
    progress.removed.add(roomId);
  }
  return progress.id;
}
