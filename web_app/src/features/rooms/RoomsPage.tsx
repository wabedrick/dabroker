import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { BedDouble, Edit, Plus, Trash2, X } from 'lucide-react';
import { useParams } from 'react-router-dom';
import toast from 'react-hot-toast';
import { roomsApi, type RoomFields, type RoomOwner } from '@/api/rooms';
import { lodgingsApi } from '@/api/lodgings';
import { propertiesApi } from '@/api/properties';
import { RoomCard } from '@/components/listings/RoomCard';
import Dialog from '@/components/safety/Dialog';
import PageHeader from '@/components/ui/PageHeader';
import { EmptyState, ErrorState, RowsLoading } from '@/components/ui/States';
import { extractApiError } from '@/lib/utils';
import type { Room } from '@/types';

const photoTypes = ['image/jpeg', 'image/png', 'image/webp'];

/** The rooms of a lodging, or the rooms and units of a property. */
export default function RoomsPage({ kind }: { kind: RoomOwner }) {
  const { id = '' } = useParams();
  const queryClient = useQueryClient();
  const key = ['rooms', kind, id];
  const [editing, setEditing] = React.useState<Room | 'new'>();
  const listing = useQuery({
    queryKey: ['rooms-listing', kind, id],
    queryFn: async (): Promise<{ title: string; currency?: string; category?: string }> => (kind === 'lodging' ? (await lodgingsApi.hostShow(id)).data.data : propertiesApi.show(id)),
  });
  const { data: rooms = [], isLoading, error, refetch } = useQuery({ queryKey: key, queryFn: () => roomsApi.list(kind, id) });
  const refresh = () => { void queryClient.invalidateQueries({ queryKey: key }); void queryClient.invalidateQueries({ queryKey: [kind, id] }); };
  const remove = useMutation({
    mutationFn: (room: Room) => roomsApi.remove(kind, id, room.id),
    onSuccess: () => toast.success('Room deleted.'), onError: (failure) => toast.error(extractApiError(failure)), onSettled: refresh,
  });
  const per = kind === 'lodging' ? ' / night' : listing.data?.category === 'rent' ? ' / month' : '';
  // Photos change while the form is open, so it always shows the newest copy of the room.
  const open = editing === 'new' ? undefined : rooms.find((room) => room.id === (editing as Room | undefined)?.id);
  return (
    <div className="page-content page-enter"><div className="container narrow">
      <PageHeader back={kind === 'lodging' ? '/host/lodgings' : '/owner/properties'} title={kind === 'lodging' ? 'Rooms' : 'Rooms and units'} subtitle={listing.data?.title}>
        <button type="button" className="btn btn-primary" onClick={() => setEditing('new')}><Plus size={18} /> Add room</button>
      </PageHeader>
      {isLoading ? <RowsLoading /> : error ? <ErrorState title="We could not load the rooms" error={error} retry={() => void refetch()} />
        : rooms.length === 0 ? <EmptyState icon={BedDouble} title="No rooms yet" text="Add each kind of room with its own price and photos." />
          : <div className="stack">{rooms.map((room) => <div key={room.id}><RoomCard room={room} kind={kind} per={per} />
            <div className="row" style={{ justifyContent: 'flex-end', gap: 4, marginTop: 4 }}>
              <button type="button" className="btn btn-ghost btn-sm" onClick={() => setEditing(room)}><Edit size={16} /> Edit</button>
              <button type="button" className="btn btn-ghost btn-sm" style={{ color: 'var(--color-danger)' }} disabled={remove.isPending} onClick={() => { if (confirm(`Delete ${room.name}?`)) remove.mutate(room); }}><Trash2 size={16} /> Delete</button></div></div>)}</div>}
      {editing && (editing === 'new' || open) && (
        <RoomDialog kind={kind} listing={id} room={open} currency={open?.currency ?? listing.data?.currency ?? 'UGX'} onChanged={refresh} onClose={() => setEditing(undefined)} />
      )}
    </div></div>
  );
}

function RoomDialog({ kind, listing, room, currency, onChanged, onClose }: {
  kind: RoomOwner; listing: string; room?: Room; currency: string; onChanged: () => void; onClose: () => void;
}) {
  const [photos, setPhotos] = React.useState<File[]>([]);
  // Kept so that a retry after a failed photo does not add the room twice.
  const savedId = React.useRef(room?.id);
  const saved = room?.media ?? room?.gallery ?? [];
  const save = useMutation({
    mutationFn: async (fields: RoomFields) => {
      savedId.current = (await roomsApi.save(kind, listing, savedId.current, fields)).id;
      for (const photo of photos) {
        await roomsApi.addPhoto(kind, listing, savedId.current, photo);
        setPhotos((left) => left.filter((other) => other !== photo));
      }
    },
    onSuccess: () => { toast.success('Room saved.'); onClose(); },
    onSettled: onChanged,
  });
  const removePhoto = useMutation({ mutationFn: (photo: string | number) => roomsApi.removePhoto(kind, listing, room!.id, photo), onError: (error) => toast.error(extractApiError(error)), onSettled: onChanged });

  function submit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const data = new FormData(event.currentTarget);
    const text = (name: string) => String(data.get(name) ?? '').trim() || null;
    const number = (name: string) => (text(name) ? Number(text(name)) : null);
    save.mutate({
      name: text('name') ?? '', price: text('price') ?? '', currency, room_type: text('room_type'), bed_type: text('bed_type'), capacity: number('capacity') ?? 1,
      quantity: number('quantity') ?? 1, description: text('description'), is_available: data.get('is_available') === 'on',
      features: (text('features') ?? '').split(',').map((item) => item.trim()).filter(Boolean),
    });
  }
  function choose(files: FileList | null) {
    const chosen = Array.from(files ?? []);
    if (chosen.some((file) => !photoTypes.includes(file.type) || file.size > 10 * 1024 * 1024)) { toast.error('Choose JPG, PNG or WebP photos up to 10 MB each.'); return; }
    setPhotos((current) => [...current, ...chosen]);
  }

  return (
    <Dialog title={room ? 'Edit room' : 'Add room'} busy={save.isPending} onClose={onClose}>
      <form onSubmit={submit}><fieldset className="stack" disabled={save.isPending} style={{ border: 'none' }}>
        <label className="form-label">Name<input name="name" className="form-control" required maxLength={255} placeholder="Deluxe double" defaultValue={room?.name} /></label>
        <div className="field-grid">
          <label className="form-label">Price ({currency})<input name="price" type="number" inputMode="decimal" min={0} step="0.01" className="form-control" required defaultValue={room?.price} /></label>
          <label className="form-label">How many like this<input name="quantity" type="number" inputMode="numeric" min={1} step={1} className="form-control" required defaultValue={room?.quantity ?? 1} /></label>
          <label className="form-label">People per room<input name="capacity" type="number" inputMode="numeric" min={1} step={1} className="form-control" required defaultValue={room?.capacity ?? 2} /></label>
          <label className="form-label">Room type<input name="room_type" className="form-control" maxLength={100} placeholder="Double, suite, dormitory" defaultValue={room?.room_type ?? ''} /></label>
          <label className="form-label">Beds<input name="bed_type" className="form-control" maxLength={100} placeholder="One queen bed" defaultValue={room?.bed_type ?? ''} /></label>
        </div>
        <label className="form-label">Features, separated by commas<input name="features" className="form-control" placeholder="Balcony, hot water" defaultValue={room?.features?.join(', ')} /></label>
        <label className="form-label">Description<textarea name="description" className="form-control" rows={3} defaultValue={room?.description ?? ''} /></label>
        <label className="row spread">Available<span className="switch"><input name="is_available" type="checkbox" defaultChecked={room?.is_available !== false} /><span className="slider" /></span></label>
        <div className="photo-strip">
          {saved.map((photo) => <div key={photo.id} className="thumb"><img src={photo.url} alt={photo.caption ?? ''} />
            <button type="button" aria-label="Delete this photo" disabled={removePhoto.isPending} onClick={() => { if (confirm('Delete this photo?')) removePhoto.mutate(photo.id); }}><X size={15} /></button></div>)}
          {photos.map((file) => <PhotoPreview key={`${file.name}-${file.lastModified}`} file={file} onRemove={() => setPhotos((current) => current.filter((other) => other !== file))} />)}
        </div>
        <label className="btn btn-secondary"><Plus size={17} /> Add photos<input type="file" multiple accept={photoTypes.join(',')} className="sr-only" onChange={(event) => { choose(event.target.files); event.target.value = ''; }} /></label>
        {save.isError && <p role="alert" className="form-error">{extractApiError(save.error)}</p>}
        <button type="submit" className="btn btn-primary">{save.isPending ? 'Saving…' : 'Save room'}</button>
      </fieldset></form>
    </Dialog>
  );
}

function PhotoPreview({ file, onRemove }: { file: File; onRemove: () => void }) {
  const [url, setUrl] = React.useState<string>();
  React.useEffect(() => { const made = URL.createObjectURL(file); setUrl(made); return () => URL.revokeObjectURL(made); }, [file]);
  return <div className="thumb">{url && <img src={url} alt={file.name} />}<button type="button" aria-label={`Remove ${file.name}`} onClick={onRemove}><X size={15} /></button></div>;
}
