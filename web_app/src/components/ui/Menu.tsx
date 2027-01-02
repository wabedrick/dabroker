import React from 'react';
import { ChevronRight, type LucideIcon } from 'lucide-react';
import { Link } from 'react-router-dom';

export function MenuGroup({ title, children }: { title: string; children: React.ReactNode }) {
  return <section className="menu-group"><h2>{title}</h2><div className="menu-card">{children}</div></section>;
}

export function MenuLink({ icon: Icon, label, note, to, href, count }: { icon: LucideIcon; label: string; note?: string; to?: string; href?: string; count?: number }) {
  const body = <><Icon size={21} aria-hidden="true" /><span>{label}{note && <small>{note}</small>}</span>{!!count && <b className="badge badge-primary">{count}</b>}<ChevronRight size={18} aria-hidden="true" /></>;
  return href ? <a className="menu-link" href={href} target="_blank" rel="noopener noreferrer">{body}</a> : <Link className="menu-link" to={to!}>{body}</Link>;
}

export function MenuButton({ icon: Icon, label, danger, disabled, onClick }: { icon: LucideIcon; label: string; danger?: boolean; disabled?: boolean; onClick: () => void }) {
  return <button type="button" className={`menu-link${danger ? ' danger' : ''}`} disabled={disabled} onClick={onClick}><Icon size={21} aria-hidden="true" /><span>{label}</span></button>;
}
