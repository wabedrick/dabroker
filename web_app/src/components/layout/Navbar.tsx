import React from 'react';
import { Link, NavLink, useLocation, useNavigate } from 'react-router-dom';
import { Bell, CalendarDays, ChevronDown, Heart, LogOut, MessageSquare, Shield, User } from 'lucide-react';
import { useAuthStore } from '@/store/authStore';
import { useCounters, useSignOut } from '@/lib/session';
import { signInPath } from '@/lib/returnPath';
import Avatar from '@/components/ui/Avatar';

const links = [
  { to: '/', label: 'Home' }, { to: '/properties', label: 'Properties' },
  { to: '/lodgings', label: 'Stays' }, { to: '/auctions', label: 'Auctions' },
];
const linkClass = ({ isActive }: { isActive: boolean }) => `nav-link${isActive ? ' active' : ''}`;

export default function Navbar() {
  const { user, isAdmin } = useAuthStore();
  const navigate = useNavigate();
  const { pathname, search } = useLocation();
  const counters = useCounters();
  const signOut = useSignOut();
  const [open, setOpen] = React.useState(false);
  const menu = React.useRef<HTMLDivElement>(null);

  React.useEffect(() => setOpen(false), [pathname]);
  React.useEffect(() => {
    if (!open) return;
    const close = (event: MouseEvent | KeyboardEvent) => {
      if (event instanceof KeyboardEvent ? event.key === 'Escape' : !menu.current?.contains(event.target as Node)) setOpen(false);
    };
    document.addEventListener('mousedown', close);
    document.addEventListener('keydown', close);
    return () => { document.removeEventListener('mousedown', close); document.removeEventListener('keydown', close); };
  }, [open]);

  const unread = counters?.unread_notifications ?? 0;
  const messages = (counters?.unread_inquiries ?? 0) + (counters?.buyer_unread_inquiries ?? 0);

  return (
    <header className="navbar">
      <div className="navbar-inner">
        <Link to="/" className="navbar-logo" aria-label="DaBroker home">Da<span>Broker</span></Link>

        <nav className="navbar-nav" aria-label="Main">
          {links.map(({ to, label }) => <NavLink key={to} to={to} end={to === '/'} className={linkClass}>{label}</NavLink>)}
          {isAdmin() && <NavLink to="/admin" className={linkClass}>Admin</NavLink>}
        </nav>

        <div className="navbar-actions">
          {user ? (
            <>
              <Link to="/notifications" className="icon-btn" title="Notifications" aria-label={unread ? `Notifications, ${unread} unread` : 'Notifications'}>
                <Bell size={20} />{unread > 0 && <span className="notif-dot" />}
              </Link>
              <Link to="/inquiries" className="icon-btn" title="Messages" aria-label={messages ? `Messages, ${messages} unread` : 'Messages'}>
                <MessageSquare size={20} />{messages > 0 && <span className="notif-dot" />}
              </Link>
              <Link to="/favorites" className="icon-btn desktop-only" title="Saved" aria-label="Saved listings"><Heart size={20} /></Link>
              <div className="dropdown desktop-only" ref={menu}>
                <button type="button" className="icon-btn" style={{ width: 'auto', gap: 6, padding: '4px 8px' }} aria-expanded={open}
                  aria-label="Account menu" onClick={() => setOpen((value) => !value)}>
                  <Avatar name={user.name} src={user.avatar} size="sm" /><ChevronDown size={14} />
                </button>
                {open && (
                  <div className="dropdown-menu">
                    <div style={{ padding: '12px 16px', borderBottom: '1px solid var(--color-border)' }}>
                      <strong>{user.name}</strong>
                      <div className="small muted">{user.email ?? user.phone}</div>
                    </div>
                    <button type="button" className="dropdown-item" onClick={() => navigate('/profile')}><User size={18} /> Profile</button>
                    <button type="button" className="dropdown-item" onClick={() => navigate('/bookings')}><CalendarDays size={18} /> My bookings</button>
                    {isAdmin() && <button type="button" className="dropdown-item" onClick={() => navigate('/admin')}><Shield size={18} /> Administration</button>}
                    <div className="dropdown-divider" />
                    <button type="button" className="dropdown-item danger" onClick={() => void signOut()}><LogOut size={18} /> Log out</button>
                  </div>
                )}
              </div>
            </>
          ) : !pathname.startsWith('/auth/') && (
            <Link to={signInPath(pathname + search)} className="btn btn-primary btn-sm">Sign in</Link>
          )}
        </div>
      </div>
    </header>
  );
}
