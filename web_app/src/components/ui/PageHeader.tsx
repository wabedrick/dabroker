import React from 'react';
import { ArrowLeft } from 'lucide-react';
import { useLocation, useNavigate } from 'react-router-dom';

/** Goes back, or to a sensible page when this one was opened from a link. */
export function useGoBack(fallback = '/') {
  const navigate = useNavigate();
  const { key } = useLocation();
  return () => (key === 'default' ? navigate(fallback) : navigate(-1));
}

export function BackButton({ to }: { to?: string }) {
  const back = useGoBack(to);
  return <button type="button" className="icon-btn" aria-label="Back" onClick={back}><ArrowLeft size={20} /></button>;
}

export default function PageHeader({ title, subtitle, back, children }: {
  title: string; subtitle?: React.ReactNode; back?: string; children?: React.ReactNode;
}) {
  return (
    <div className="page-header">
      {back && <BackButton to={back} />}
      <div><h1>{title}</h1>{subtitle && <p className="muted">{subtitle}</p>}</div>
      {children && <div className="page-header-actions">{children}</div>}
    </div>
  );
}
