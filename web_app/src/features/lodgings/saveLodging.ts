export interface HostRoom {
  id?: string;
  name: string;
  capacity: string;
  price: string;
}

// Keep confirmed progress so a failed photo/room request can be retried without
// creating another listing or repeating earlier successful uploads.
export interface SaveProgress {
  id?: string;
  uploaded: Set<File>;
  roomIds: Map<HostRoom, string>;
  removed: Set<string>;
}

interface SaveApi {
  save: (id: string | undefined, data: Record<string, unknown>) => Promise<string>;
  upload: (id: string, file: File) => Promise<void>;
  room: (id: string, roomId: string | undefined, data: Record<string, unknown>) => Promise<string>;
  removeRoom: (id: string, roomId: string) => Promise<void>;
}

export async function saveLodging(
  api: SaveApi, progress: SaveProgress, data: Record<string, unknown>,
  files: File[], rooms: HostRoom[], removedRooms: string[],
) {
  progress.id = await api.save(progress.id, data);
  for (const file of files) {
    if (progress.uploaded.has(file)) continue;
    await api.upload(progress.id, file);
    progress.uploaded.add(file);
  }
  for (const room of rooms) {
    const roomId = room.id ?? progress.roomIds.get(room);
    const saved = await api.room(progress.id, roomId, {
      name: room.name.trim(), capacity: Number(room.capacity),
      price: room.price, currency: data.currency,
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
