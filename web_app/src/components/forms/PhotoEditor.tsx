import React from 'react';
import { ImagePlus, Star, X } from 'lucide-react';
import toast from 'react-hot-toast';
import { photoProblem, type FormPhoto } from '@/lib/listingPhotos';

/** Adds, removes and orders a listing's photos. Nothing is sent until the listing is saved. */
export default function PhotoEditor({ photos, onChange }: { photos: FormPhoto[]; onChange: (photos: FormPhoto[]) => void }) {
  function add(files: FileList | null) {
    const chosen = Array.from(files ?? []);
    const problem = photoProblem(chosen);
    if (problem) { toast.error(problem); return; }
    onChange([...photos, ...chosen.map((file) => ({ key: crypto.randomUUID(), file }))]);
  }
  return (
    <div className="stack">
      <label className="photo-drop" onDragOver={(event) => event.preventDefault()} onDrop={(event) => { event.preventDefault(); add(event.dataTransfer.files); }}>
        <span className="icon-disc"><ImagePlus size={22} /></span>
        <strong>Add photos</strong>
        <span className="small muted">Choose or drop them here. JPG, PNG or WebP, up to 10 MB each.</span>
        <input id="photo-upload" type="file" accept="image/jpeg,image/png,image/webp" multiple className="sr-only" onChange={(event) => { add(event.target.files); event.target.value = ''; }} />
      </label>
      {photos.length > 0 && <ul className="photo-list">{photos.map((photo, index) => (
        <li key={photo.key}>
          <Preview photo={photo} />
          {index === 0 ? <span className="cover-label">Cover</span>
            : <button type="button" className="make-cover" onClick={() => onChange([photo, ...photos.filter((other) => other !== photo)])}><Star size={14} /> Make cover</button>}
          <button type="button" className="remove-photo" aria-label={`Remove photo ${index + 1}`} onClick={() => onChange(photos.filter((other) => other !== photo))}><X size={16} /></button>
        </li>))}</ul>}
    </div>
  );
}

function Preview({ photo }: { photo: FormPhoto }) {
  const [url, setUrl] = React.useState(photo.url);
  React.useEffect(() => {
    if (!photo.file) return;
    const made = URL.createObjectURL(photo.file);
    setUrl(made);
    return () => URL.revokeObjectURL(made);
  }, [photo.file]);
  return url ? <img src={url} alt={photo.file?.name ?? ''} /> : null;
}
