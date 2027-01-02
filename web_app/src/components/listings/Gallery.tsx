import React from 'react';
import { ChevronLeft, ChevronRight, Images, X } from 'lucide-react';
import ReportButton from '@/components/safety/ReportButton';
import type { PropertyMedia } from '@/types';
import ListingPhoto from './ListingPhoto';

/** Photos of a listing: a grid on wide screens, swiped sideways on phones, full screen when opened. */
export default function Gallery({ media, title, kind, canReport = false }: { media: PropertyMedia[]; title: string; kind: 'property' | 'lodging'; canReport?: boolean }) {
  const photos = media.filter((photo) => photo.url);
  const [open, setOpen] = React.useState<number>();
  if (photos.length === 0) {
    return <div className="gallery"><div style={{ height: 'clamp(200px, 30vw, 340px)', borderRadius: 24, overflow: 'hidden' }}><ListingPhoto kind={kind} size={56} /></div></div>;
  }
  const shape = photos.length === 1 ? ' one' : photos.length === 2 ? ' two' : photos.length < 5 ? ' three' : '';
  return (
    <div className="gallery">
      <div className={`gallery-grid${shape}`}>
        {photos.map((photo, index) => (
          <button key={photo.id} type="button" aria-label={`Photo ${index + 1} of ${photos.length}`} onClick={() => setOpen(index)}>
            <ListingPhoto media={[{ ...photo, thumbnail_url: undefined, thumb_url: undefined, preview_url: undefined }]} kind={kind} alt={photo.caption ?? `${title}, photo ${index + 1}`} eager={index === 0} />
          </button>
        ))}
      </div>
      <button type="button" className="gallery-count" onClick={() => setOpen(0)}><Images size={17} /> {photos.length} {photos.length === 1 ? 'photo' : 'photos'}</button>
      {open !== undefined && <PhotoViewer photos={photos} start={open} title={title} canReport={canReport} onClose={() => setOpen(undefined)} />}
    </div>
  );
}

export function PhotoViewer({ photos, start = 0, title, canReport = false, onClose }: {
  photos: PropertyMedia[]; start?: number; title: string; canReport?: boolean; onClose: () => void;
}) {
  const ref = React.useRef<HTMLDialogElement>(null);
  const touch = React.useRef<number | null>(null);
  const [index, setIndex] = React.useState(start);
  const move = (step: number) => setIndex((current) => Math.min(photos.length - 1, Math.max(0, current + step)));
  React.useEffect(() => {
    const dialog = ref.current;
    dialog?.showModal();
    return () => dialog?.close();
  }, []);
  const photo = photos[index];
  return (
    <dialog ref={ref} className="viewer" aria-label={`Photos of ${title}`} onCancel={(event) => { if (event.target === event.currentTarget) { event.preventDefault(); onClose(); } }}
      onKeyDown={(event) => { if (event.key === 'ArrowLeft') move(-1); if (event.key === 'ArrowRight') move(1); }}>
      <header>
        <span aria-live="polite">{index + 1} of {photos.length}</span>
        <div className="row" style={{ gap: 4 }}>
          {canReport && <ReportButton key={photo.id} type="photo" id={photo.uuid ?? photo.id} iconOnly />}
          <button type="button" className="icon-btn" aria-label="Close photos" onClick={onClose}><X size={22} /></button>
        </div>
      </header>
      <div className="viewer-stage" onTouchStart={(event) => { touch.current = event.touches[0].clientX; }}
        onTouchEnd={(event) => {
          const moved = event.changedTouches[0].clientX - (touch.current ?? event.changedTouches[0].clientX);
          if (Math.abs(moved) > 50) move(moved > 0 ? -1 : 1);
        }}>
        <img src={photo.url} alt={photo.caption ?? `${title}, photo ${index + 1}`} />
        {index > 0 && <button type="button" className="prev" aria-label="Previous photo" onClick={() => move(-1)}><ChevronLeft /></button>}
        {index < photos.length - 1 && <button type="button" className="next" aria-label="Next photo" onClick={() => move(1)}><ChevronRight /></button>}
      </div>
    </dialog>
  );
}
