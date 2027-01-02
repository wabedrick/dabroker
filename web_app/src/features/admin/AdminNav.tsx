import React from 'react';
import { NavLink, Outlet, useLocation } from 'react-router-dom';
import PageHeader from '@/components/ui/PageHeader';

const pages = [
  ['/admin', 'Dashboard'], ['/admin/users', 'Users'], ['/admin/properties', 'Properties'], ['/admin/lodgings', 'Lodgings'],
  ['/admin/verifications', 'Owner verification'], ['/admin/reports', 'Reports'], ['/admin/settlements', 'Payouts and refunds'],
  ['/admin/deletion-requests', 'Deletion requests'], ['/admin/marketplace-rollout', 'Marketplace rollout'],
  ['/admin/marketplace-catalog', 'Marketplace catalog'], ['/admin/billing', 'Billing records'], ['/admin/logs', 'Moderation logs'],
];

/** The same menu above every administration page. */
export default function AdminNav() {
  const { pathname } = useLocation();
  const nav = React.useRef<HTMLElement>(null);
  // On a phone the menu scrolls sideways, so bring the open page's button into view.
  React.useEffect(() => {
    const active = nav.current?.querySelector<HTMLElement>('.active');
    if (active && nav.current) nav.current.scrollLeft = active.offsetLeft - nav.current.offsetLeft - 16;
  }, [pathname]);
  return (
    <div className="admin-area">
      <div className="container">
        <PageHeader title="Administration" />
        <nav ref={nav} className="chip-row" aria-label="Administration">
          {pages.map(([to, label]) => <NavLink key={to} to={to} end={to === '/admin'} className={({ isActive }) => `chip${isActive ? ' active' : ''}`}>{label}</NavLink>)}
        </nav>
      </div>
      <Outlet />
    </div>
  );
}
