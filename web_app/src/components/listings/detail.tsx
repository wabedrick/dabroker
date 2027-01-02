import React from 'react';
import { Share2 } from 'lucide-react';
import toast from 'react-hot-toast';
import Avatar from '@/components/ui/Avatar';
import { BackButton } from '@/components/ui/PageHeader';
import BlockButton from '@/components/safety/BlockButton';
import ReportButton from '@/components/safety/ReportButton';
import type { Property, PropertyOwner } from '@/types';

export function ShareButton({ title }: { title: string }) {
  async function share() {
    const url = window.location.href;
    try {
      if (navigator.share) await navigator.share({ title, url });
      else {
        await navigator.clipboard.writeText(url);
        toast.success('Link copied.');
      }
    } catch (error) {
      if ((error as Error).name !== 'AbortError') toast.error('Could not share this page.');
    }
  }
  return <button type="button" className="icon-btn" aria-label="Share" title="Share" onClick={() => void share()}><Share2 size={20} /></button>;
}

export function DetailTools({ back, children }: { back: string; children: React.ReactNode }) {
  return <div className="detail-tools"><BackButton to={back} /><div>{children}</div></div>;
}

export function LongText({ text }: { text: string }) {
  const [open, setOpen] = React.useState(false);
  const long = text.length > 420 || text.split('\n').length > 6;
  return <>
    <p className={`long-text${long && !open ? ' clamped' : ''}`}>{text}</p>
    {long && <button type="button" className="text-button" aria-expanded={open} onClick={() => setOpen(!open)}>{open ? 'Show less' : 'Read more'}</button>}
  </>;
}

/** What DaBroker staff have checked. Each badge says exactly what was checked. */
export function CheckBadges({ checks, ownershipReviewed }: { checks?: Property['identity_checks']; ownershipReviewed?: boolean }) {
  return <>
    {checks?.physically_inspected && <span className="badge badge-success">Physically inspected</span>}
    {checks?.identity_verified && <span className="badge badge-success">Listing manager identity verified</span>}
    {checks?.organization_verified && <span className="badge badge-success">Owning organization verified</span>}
    {ownershipReviewed && <span className="badge badge-success">Ownership evidence reviewed</span>}
  </>;
}

export function PersonCard({ person, role, mine, children }: { person: PropertyOwner; role?: string | null; mine: boolean; children?: React.ReactNode }) {
  return <>
    <div className="person">
      <Avatar name={person.name} src={person.avatar} size="lg" />
      <div><strong>{person.name}</strong>{role && <p className="muted">{role}</p>}</div>
      {children}
    </div>
    {!mine && <div className="row" style={{ marginTop: 12, gap: 4 }}>
      <ReportButton type="user" id={person.id} label={`Report ${person.name}`} />
      <BlockButton userId={person.id} name={person.name} />
    </div>}
  </>;
}
