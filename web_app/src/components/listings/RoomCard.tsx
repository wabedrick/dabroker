import React from 'react';
import { Check, Images } from 'lucide-react';
import type { Room } from '@/types';
import { formatPrice } from '@/lib/utils';
import { PhotoViewer } from './Gallery';
import ListingPhoto from './ListingPhoto';

export const roomLine = (room: Room): string => [
  room.room_type, room.bed_type, room.capacity ? `Sleeps ${room.capacity}` : null,
].filter(Boolean).join(' · ');

/** One room of a lodging or a property. With `onChoose` it can be picked for a booking. */
export function RoomCard({ room, kind, per, chosen, onChoose }: {
  room: Room; kind: 'property' | 'lodging'; per: string; chosen?: boolean; onChoose?: () => void;
}) {
  const [open, setOpen] = React.useState(false);
  const photos = room.media ?? room.gallery ?? [];
  const closed = room.is_available === false;
  return (
    <article className={`room-option${chosen ? ' chosen' : ''}`}>
      <button type="button" className="thumb" disabled={photos.length === 0} aria-label={photos.length ? `See photos of ${room.name}` : `No photos of ${room.name}`} onClick={() => setOpen(true)}>
        <ListingPhoto media={photos} kind={kind} size={26} />
        {photos.length > 1 && <span className="thumb-count"><Images size={13} /> {photos.length}</span>}
      </button>
      <div className="record-main">
        <h3 className="record-title">{room.name}</h3>
        {roomLine(room) && <p className="small muted">{roomLine(room)}</p>}
        {room.description && <p className="small muted">{room.description}</p>}
        {!!room.features?.length && <p className="small muted">{room.features.join(', ')}</p>}
        <div className="row spread" style={{ gap: 8, marginTop: 4 }}>
          <strong className="listing-card-price">{formatPrice(room.price, room.currency)}<small>{per}</small></strong>
          {closed ? <span className="badge badge-muted">Not available</span>
            : onChoose && <button type="button" className={`btn btn-sm ${chosen ? 'btn-primary' : 'btn-outline'}`} aria-pressed={chosen} onClick={onChoose}>{chosen && <Check size={16} />}{chosen ? 'Chosen' : 'Choose'}</button>}
        </div>
      </div>
      {open && <PhotoViewer photos={photos} title={room.name} onClose={() => setOpen(false)} />}
    </article>
  );
}
