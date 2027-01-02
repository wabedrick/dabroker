import { NavLink, useLocation } from 'react-router-dom';
import { CalendarDays, Heart, Home, Search, User } from 'lucide-react';

const tabs = [
  { to: '/', label: 'Home', icon: Home, under: [] },
  { to: '/properties', label: 'Explore', icon: Search, under: ['/lodgings', '/auctions'] },
  { to: '/favorites', label: 'Saved', icon: Heart, under: [] },
  { to: '/bookings', label: 'Bookings', icon: CalendarDays, under: [] },
  { to: '/profile', label: 'Profile', icon: User, under: [] },
];

/** The same five tabs as the phone app, on small screens only. */
export default function BottomNav() {
  const { pathname } = useLocation();
  return (
    <nav className="bottom-nav" aria-label="Tabs">
      <div className="bottom-nav-inner">
        {tabs.map(({ to, label, icon: Icon, under }) => (
          <NavLink key={to} to={to} end={to === '/'} className={({ isActive }) =>
            `bottom-nav-item${isActive || under.some((path) => pathname.startsWith(path)) ? ' active' : ''}`}>
            <span className="bottom-nav-item-icon"><Icon size={22} /></span>{label}
          </NavLink>
        ))}
      </div>
    </nav>
  );
}
