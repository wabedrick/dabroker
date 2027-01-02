import React from 'react';
import { Gavel, Home, Hotel } from 'lucide-react';
import type { PropertyMedia } from '@/types';

const icons = { property: Home, lodging: Hotel, auction: Gavel };

export const photoUrl = (media?: PropertyMedia[]): string | undefined =>
  media?.[0]?.thumbnail_url ?? media?.[0]?.thumb_url ?? media?.[0]?.preview_url ?? media?.[0]?.url;

/** A listing's first photo, or a quiet icon when there is none or it fails to load. */
export default function ListingPhoto({ media, kind, alt = '', size = 32, eager = false }: {
  media?: PropertyMedia[]; kind: keyof typeof icons; alt?: string; size?: number; eager?: boolean;
}) {
  const url = photoUrl(media);
  const [failed, setFailed] = React.useState<string>();
  const Icon = icons[kind];
  if (!url || failed === url) return <div className="photo-empty"><Icon size={size} aria-hidden="true" /></div>;
  return <img src={url} alt={alt} loading={eager ? 'eager' : 'lazy'} onError={() => setFailed(url)} />;
}
