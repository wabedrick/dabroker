import React from 'react';
import { CloudOff, type LucideIcon } from 'lucide-react';
import { extractApiError } from '@/lib/utils';

export function EmptyState({ icon: Icon, title, text, children }: { icon: LucideIcon; title: string; text?: string; children?: React.ReactNode }) {
  return (
    <div className="empty-state">
      <div className="empty-state-icon"><Icon size={30} /></div>
      <h2>{title}</h2>
      {text && <p>{text}</p>}
      {children}
    </div>
  );
}

export function ErrorState({ title, error, retry }: { title: string; error?: unknown; retry?: () => void }) {
  return (
    <div role="alert">
      <EmptyState icon={CloudOff} title={title} text={error ? extractApiError(error) : undefined}>
        {retry && <button type="button" className="btn btn-secondary" onClick={retry}>Try again</button>}
      </EmptyState>
    </div>
  );
}

export function RowsLoading({ rows = 4, height = 104 }: { rows?: number; height?: number }) {
  return (
    <div className="stack" role="status" aria-label="Loading">
      {Array.from({ length: rows }, (_, index) => <div key={index} className="skeleton" style={{ height, borderRadius: 20 }} />)}
    </div>
  );
}

export function CardsLoading({ cards = 8 }: { cards?: number }) {
  return (
    <div className="listing-grid" role="status" aria-label="Loading">
      {Array.from({ length: cards }, (_, index) => (
        <div key={index} className="stack-sm">
          <div className="skeleton" style={{ aspectRatio: '4 / 3', borderRadius: 20 }} />
          <div className="skeleton" style={{ height: 18, width: '70%' }} />
          <div className="skeleton" style={{ height: 14, width: '45%' }} />
        </div>
      ))}
    </div>
  );
}
