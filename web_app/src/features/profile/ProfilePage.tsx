import { useNavigate } from 'react-router-dom';
import { useMutation, useQuery } from '@tanstack/react-query';
import { Edit, LogOut, Home, Hotel, BookOpen, MessageSquare, Shield, Moon, Sun, ChevronRight, User } from 'lucide-react';
import { useAuthStore } from '@/store/authStore';
import { useThemeStore } from '@/store/themeStore';
import { authApi } from '@/api/auth';
import { extractApiError, getInitials } from '@/lib/utils';
import toast from 'react-hot-toast';

export default function ProfilePage() {
  const navigate = useNavigate();
  const { user, logout, isAdmin, isOwner, isHost, setUser } = useAuthStore();
  const { theme, toggleTheme } = useThemeStore();

  // Refresh user data on mount
  const profile = useQuery({
    queryKey: ['me'],
    queryFn: () => authApi.me().then((r) => { setUser(r.data); return r.data; }),
  });
  const addCapability = useMutation({
    mutationFn: authApi.addCapability,
    onSuccess: async () => { await profile.refetch(); },
    onError: (error) => toast.error(extractApiError(error)),
  });

  async function handleLogout() {
    try {
      await authApi.logout();
    } catch {
      toast.error('Could not sign out. Please try again.');
      return;
    }
    logout();
    navigate('/auth/login');
    toast.success('Signed out successfully');
  }

  if (!user) return null;

  const menuItems = [
    ...(isOwner() ? [{ icon: <Home size={18} />, label: 'My Properties', path: '/owner/properties' }] : []),
    ...(isHost() ? [{ icon: <Hotel size={18} />, label: 'My Lodgings', path: '/host/lodgings' }] : []),
    ...(isHost() ? [{ icon: <BookOpen size={18} />, label: 'Host Reservations', path: '/host/bookings' }] : []),
    { icon: <BookOpen size={18} />, label: 'My Bookings', path: '/bookings' },
    { icon: <MessageSquare size={18} />, label: 'Messages & Inquiries', path: '/inquiries' },
    ...(isAdmin() ? [{ icon: <Shield size={18} />, label: 'Admin Panel', path: '/admin' }] : []),
  ];

  return (
    <div className="page-content page-enter">
      <div className="container" style={{ maxWidth: 640 }}>
        {/* Profile header */}
        <div className="card" style={{ padding: 28, marginBottom: 16 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 20, marginBottom: 20 }}>
            <div className="avatar avatar-xl">
              {user.avatar
                ? <img src={user.avatar} alt={user.name} style={{ width: '100%', height: '100%', objectFit: 'cover', borderRadius: '50%' }} />
                : getInitials(user.name)}
            </div>
            <div style={{ flex: 1 }}>
              <h2 style={{ fontSize: '1.4rem', marginBottom: 4 }}>{user.name}</h2>
              <p style={{ color: 'var(--color-text-muted)', fontSize: '0.9rem' }}>{user.email ?? user.phone}</p>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 8 }}>
                {user.roles.map((r) => (
                  <span key={r} className="badge badge-primary" style={{ textTransform: 'capitalize' }}>{r.replace('_', ' ')}</span>
                ))}
              </div>
            </div>
            <button className="btn btn-ghost btn-sm" onClick={() => navigate('/profile/edit')} id="edit-profile">
              <Edit size={15} /> Edit
            </button>
          </div>
        </div>

        {/* Menu */}
        {!isAdmin() && <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 16 }}>
          {(['seller', 'host', 'professional'] as const).filter((role) => !user.roles.includes(role)).map((role) => (
            <button key={role} className="btn btn-secondary" disabled={addCapability.isPending}
              onClick={() => addCapability.mutate(role)}>
              {{ seller: 'List my own property', host: 'List my accommodation', professional: 'Add professional service provider role' }[role]}
            </button>
          ))}
        </div>}
        <div className="card" style={{ overflow: 'hidden', marginBottom: 16 }}>
          {menuItems.map((item, idx) => (
            <button
              key={item.path}
              onClick={() => navigate(item.path)}
              style={{
                display: 'flex', alignItems: 'center', gap: 14, padding: '14px 20px',
                width: '100%', border: 'none', background: 'none', cursor: 'pointer',
                color: 'var(--color-text)', fontWeight: 500, fontSize: '0.95rem',
                transition: 'background 0.15s ease', textAlign: 'left',
                borderBottom: idx < menuItems.length - 1 ? '1px solid var(--color-border-subtle)' : 'none',
              }}
              onMouseEnter={(e) => (e.currentTarget.style.background = 'var(--color-surface-2)')}
              onMouseLeave={(e) => (e.currentTarget.style.background = 'none')}
              id={`profile-${item.label.toLowerCase().replace(/\s/g, '-')}`}
            >
              <span style={{ color: 'var(--color-primary)' }}>{item.icon}</span>
              <span style={{ flex: 1 }}>{item.label}</span>
              <ChevronRight size={16} style={{ color: 'var(--color-text-faint)' }} />
            </button>
          ))}
        </div>

        {/* Preferences */}
        <div className="card" style={{ overflow: 'hidden', marginBottom: 16 }}>
          {/* Theme toggle */}
          <div style={{ display: 'flex', alignItems: 'center', gap: 14, padding: '14px 20px', borderBottom: '1px solid var(--color-border-subtle)' }}>
            <span style={{ color: 'var(--color-primary)' }}>{theme === 'dark' ? <Moon size={18} /> : <Sun size={18} />}</span>
            <span style={{ flex: 1, fontWeight: 500 }}>Dark Mode</span>
            <label style={{ position: 'relative', display: 'inline-block', width: 44, height: 24, cursor: 'pointer' }}>
              <input type="checkbox" checked={theme === 'dark'} onChange={toggleTheme} style={{ opacity: 0, width: 0, height: 0 }} id="theme-toggle" />
              <span style={{
                position: 'absolute', cursor: 'pointer', inset: 0,
                background: theme === 'dark' ? 'var(--color-primary)' : 'var(--color-surface-3)',
                borderRadius: 12, transition: 'background 0.25s ease',
              }}>
                <span style={{
                  position: 'absolute', height: 18, width: 18, left: theme === 'dark' ? 22 : 4, bottom: 3,
                  background: '#fff', borderRadius: '50%', transition: 'left 0.25s ease',
                }} />
              </span>
            </label>
          </div>

          {/* Notification prefs */}
          <button
            onClick={() => navigate('/notifications')}
            style={{ display: 'flex', alignItems: 'center', gap: 14, padding: '14px 20px', width: '100%', border: 'none', background: 'none', cursor: 'pointer', color: 'var(--color-text)', fontWeight: 500, fontSize: '0.95rem' }}
            onMouseEnter={(e) => (e.currentTarget.style.background = 'var(--color-surface-2)')}
            onMouseLeave={(e) => (e.currentTarget.style.background = 'none')}
          >
            <span style={{ color: 'var(--color-primary)' }}>🔔</span>
            <span style={{ flex: 1 }}>Notification Settings</span>
            <ChevronRight size={16} style={{ color: 'var(--color-text-faint)' }} />
          </button>
        </div>

        {/* Logout */}
        <div className="card" style={{ overflow: 'hidden' }}>
          <button
            onClick={handleLogout}
            id="logout-btn"
            style={{ display: 'flex', alignItems: 'center', gap: 14, padding: '14px 20px', width: '100%', border: 'none', background: 'none', cursor: 'pointer', color: 'var(--color-danger)', fontWeight: 600, fontSize: '0.95rem' }}
            onMouseEnter={(e) => (e.currentTarget.style.background = 'var(--color-danger-light)')}
            onMouseLeave={(e) => (e.currentTarget.style.background = 'none')}
          >
            <LogOut size={18} /> Sign Out
          </button>
        </div>
      </div>
    </div>
  );
}
