import React from 'react';
import { Link } from 'react-router-dom';
import { capitalize, formatLocation } from '@/lib/utils';
import type { PropertyMedia } from '@/types';
import ListingPhoto from './ListingPhoto';

/** A listing in its owner's own list. */
export default function OwnerRow({ to, title, media, kind, status, city, state, price, children }: {
  to: string; title: string; media?: PropertyMedia[]; kind: 'property' | 'lodging'; status?: string; city?: string; state?: string; price: string; children: React.ReactNode;
}) {
  const look = status === 'approved' ? 'badge-success' : status === 'rejected' ? 'badge-danger' : 'badge-warning';
  return (
    <article className="record">
      <div className="thumb"><ListingPhoto media={media} kind={kind} size={26} /></div>
      <div className="record-main">
        <h2 className="record-title"><Link to={to}>{title}</Link></h2>
        <p className="small muted">{[formatLocation(city, state), price].filter(Boolean).join(' · ')}</p>
        <span><span className={`badge ${look}`}>{capitalize(status ?? 'pending')}</span></span>
      </div>
      <div className="record-actions">{children}</div>
    </article>
  );
}
