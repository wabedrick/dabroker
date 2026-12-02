import React from 'react';
import { authApi } from '@/api/auth';
import toast from 'react-hot-toast';
import { NavLink, useNavigate } from 'react-router-dom';
import {
  Home, Hotel, Bell, User, Moon, Sun, Menu, X, LogOut,
  Shield, Heart, BookOpen, ChevronDown, MessageSquare, Gavel,
} from 'lucide-react';
import { useAuthStore } from '@/store/authStore';
import { useThemeStore } from '@/store/themeStore';
import { useQuery } from '@tanstack/react-query';
import { notificationsApi } from '@/api/inquiries';
import { getInitials } from '@/lib/utils';

export default function Navbar() {
  const { user, logout, isAuthenticated, isAdmin } = useAuthStore();
  const { theme, toggleTheme } = useThemeStore();
  const navigate = useNavigate();
  const [menuOpen, setMenuOpen] = React.useState(false);
  const [profileOpen, setProfileOpen] = React.useState(false);
  const profileRef = React.useRef<HTMLDivElement>(null);

  const { data: counters } = useQuery({
    queryKey: ['notif-counters'],
    queryFn: () => notificationsApi.getCounters().then((r) => r.data),
    enabled: isAuthenticated(),
    refetchInterval: 30_000,
  });

  // Close dropdown on outside click
  React.useEffect(() => {
    function handler(e: MouseEvent) {
      if (profileRef.current && !profileRef.current.contains(e.target as Node)) {
        setProfileOpen(false);
      }
    }
    document.addEventListener('mousedown', handler);
    return () => document.removeEventListener('mousedown', handler);
  }, []);

  async function handleLogout() {
    try {
      await authApi.logout();
    } catch {
      toast.error('Could not sign out. Please try again.');
      return;
    }
    logout();
    setProfileOpen(false);
    navigate('/auth/login');
  }

  const hasNotifs = (counters?.total ?? 0) > 0;

  return (
    <>
      <nav className="navbar">
        <div className="navbar-inner">
          {/* Logo */}
          <NavLink to="/" className="navbar-logo">
            Da<span>Broker</span>
          </NavLink>

          {/* Desktop nav */}
          <div className="navbar-nav">
            <NavLink to="/" end className={({ isActive }) => `nav-link${isActive ? ' active' : ''}`}>
              Properties
            </NavLink>
            <NavLink to="/lodgings" className={({ isActive }) => `nav-link${isActive ? ' active' : ''}`}>
              Lodgings
            </NavLink>
            <NavLink to="/auctions" className={({ isActive }) => `nav-link${isActive ? ' active' : ''}`}>
              Auctions
            </NavLink>
            {isAdmin() && (
              <NavLink to="/admin" className={({ isActive }) => `nav-link${isActive ? ' active' : ''}`}>
                Admin
              </NavLink>
            )}
          </div>

          {/* Actions */}
          <div className="navbar-actions">
            {/* Theme toggle */}
            <button className="icon-btn" onClick={toggleTheme} title="Toggle theme" aria-label="Toggle theme">
              {theme === 'dark' ? <Sun size={18} /> : <Moon size={18} />}
            </button>

            {isAuthenticated() ? (
              <>
                {/* Notifications */}
                <button
                  className="icon-btn"
                  onClick={() => navigate('/notifications')}
                  title="Notifications"
                  aria-label="Notifications"
                >
                  <Bell size={18} />
                  {hasNotifs && <span className="notif-dot" />}
                </button>

                {/* Favorites */}
                <button className="icon-btn" onClick={() => navigate('/favorites')} title="Favorites" aria-label="Favorites">
                  <Heart size={18} />
                </button>

                {/* Profile dropdown */}
                <div className="dropdown" ref={profileRef}>
                  <button
                    className="icon-btn"
                    style={{ gap: 6, width: 'auto', padding: '6px 10px' }}
                    onClick={() => setProfileOpen((v) => !v)}
                    aria-label="Profile menu"
                  >
                    <span className="avatar avatar-sm">
                      {user?.avatar
                        ? <img src={user.avatar} alt={user.name} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                        : getInitials(user?.name)}
                    </span>
                    <ChevronDown size={14} style={{ opacity: 0.6 }} />
                  </button>

                  {profileOpen && (
                    <div className="dropdown-menu">
                      <div style={{ padding: '12px 16px', borderBottom: '1px solid var(--color-border)' }}>
                        <div style={{ fontWeight: 600, fontSize: '0.9rem', color: 'var(--color-text)' }}>{user?.name}</div>
                        <div style={{ fontSize: '0.8rem', color: 'var(--color-text-muted)' }}>
                          {user?.email ?? user?.phone}
                        </div>
                      </div>
                      <button className="dropdown-item" onClick={() => { navigate('/profile'); setProfileOpen(false); }}>
                        <User size={16} /> Profile
                      </button>
                      <button className="dropdown-item" onClick={() => { navigate('/bookings'); setProfileOpen(false); }}>
                        <BookOpen size={16} /> My Bookings
                      </button>
                      <button className="dropdown-item" onClick={() => { navigate('/inquiries'); setProfileOpen(false); }}>
                        <MessageSquare size={16} /> Messages
                        {(counters?.inquiries ?? 0) > 0 && (
                          <span className="badge badge-danger" style={{ marginLeft: 'auto' }}>{counters!.inquiries}</span>
                        )}
                      </button>
                      {isAdmin() && (
                        <button className="dropdown-item" onClick={() => { navigate('/admin'); setProfileOpen(false); }}>
                          <Shield size={16} /> Admin Panel
                        </button>
                      )}
                      <div className="dropdown-divider" />
                      <button className="dropdown-item danger" onClick={handleLogout}>
                        <LogOut size={16} /> Logout
                      </button>
                    </div>
                  )}
                </div>
              </>
            ) : (
              <button className="btn btn-primary btn-sm" onClick={() => navigate('/auth/login')}>
                Sign In
              </button>
            )}

            {/* Mobile hamburger */}
            <button
              className="icon-btn"
              style={{ display: 'none' }}
              id="nav-mobile-toggle"
              onClick={() => setMenuOpen((v) => !v)}
              aria-label="Toggle mobile menu"
            >
              {menuOpen ? <X size={20} /> : <Menu size={20} />}
            </button>
          </div>
        </div>
      </nav>

      {/* Mobile menu */}
      {menuOpen && (
        <div
          style={{
            position: 'fixed', inset: 0, top: 'var(--navbar-height)',
            background: 'var(--color-surface)',
            zIndex: 'calc(var(--z-sticky) - 1)',
            padding: '24px 20px',
            display: 'flex', flexDirection: 'column', gap: 8,
          }}
        >
          {[
            { to: '/', label: 'Properties', icon: <Home size={18} /> },
            { to: '/lodgings', label: 'Lodgings', icon: <Hotel size={18} /> },
            { to: '/auctions', label: 'Auctions', icon: <Gavel size={18} /> },
          ].map(({ to, label, icon }) => (
            <NavLink
              key={to}
              to={to}
              end={to === '/'}
              className={({ isActive }) => `dropdown-item${isActive ? ' active' : ''}`}
              onClick={() => setMenuOpen(false)}
              style={{ borderRadius: 10 }}
            >
              {icon} {label}
            </NavLink>
          ))}
          {isAuthenticated() ? (
            <>
              <NavLink to="/profile" className="dropdown-item" onClick={() => setMenuOpen(false)} style={{ borderRadius: 10 }}>
                <User size={18} /> Profile
              </NavLink>
              <button className="dropdown-item danger" onClick={handleLogout} style={{ borderRadius: 10 }}>
                <LogOut size={18} /> Logout
              </button>
            </>
          ) : (
            <NavLink to="/auth/login" className="btn btn-primary" onClick={() => setMenuOpen(false)}>
              Sign In
            </NavLink>
          )}
        </div>
      )}

      <style>{`
        @media (max-width: 768px) {
          #nav-mobile-toggle { display: inline-flex !important; }
          .navbar-nav { display: none !important; }
        }
      `}</style>
    </>
  );
}
