/** A photo in a listing form: one the server has, or a file waiting to be sent. The first is the cover. */
export interface FormPhoto { key: string; url?: string; file?: File }

interface PhotoApi {
  remove: (photoId: string) => Promise<unknown>;
  /** The key makes a repeated upload return the photo already saved. */
  upload: (file: File, key: string) => Promise<string>;
  order: (photoIds: string[]) => Promise<unknown>;
}

/** Sends only what changed. `sent` remembers finished uploads, so a retry continues where it stopped. */
export async function savePhotos(api: PhotoApi, before: string[], photos: FormPhoto[], sent: Map<string, string>): Promise<void> {
  const kept = new Set(photos.filter((photo) => !photo.file).map((photo) => photo.key));
  for (const photoId of before) if (!kept.has(photoId)) await api.remove(photoId);
  for (const photo of photos) {
    if (photo.file && !sent.has(photo.key)) sent.set(photo.key, await api.upload(photo.file, photo.key));
  }
  const wanted = photos.map((photo) => (photo.file ? sent.get(photo.key)! : photo.key));
  // The server adds new photos at the end.
  const natural = [...before.filter((photoId) => kept.has(photoId)), ...photos.filter((photo) => photo.file).map((photo) => sent.get(photo.key)!)];
  if (wanted.some((photoId, index) => photoId !== natural[index])) await api.order(wanted);
}

export const photoProblem = (files: { type: string; size: number }[]): string | null =>
  (files.some((file) => !['image/jpeg', 'image/png', 'image/webp'].includes(file.type) || file.size > 10 * 1024 * 1024)
    ? 'Choose JPG, PNG or WebP photos up to 10 MB each.' : null);
