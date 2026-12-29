import React from 'react';
import { useQuery } from '@tanstack/react-query';
import { NavLink, Outlet, useNavigate } from 'react-router-dom';
import { BarChart2, Users, Home, Hotel, FileText, TrendingUp, Activity } from 'lucide-react';
import { adminApi } from '@/api/admin';
import { formatNumber } from '@/lib/utils';
import { AreaChart, Area, XAxis, YAxis, Tooltip, ResponsiveContainer, CartesianGrid } from 'recharts';

export default function AdminDashboard() {
  const { data: stats, isLoading: statsLoading } = useQuery({
    queryKey: ['admin-stats'],
    queryFn: () => adminApi.stats().then((r) => r.data),
  });

  const { data: analytics } = useQuery({
    queryKey: ['admin-analytics'],
    queryFn: () => adminApi.analytics(30).then((r) => r.data),
  });

  const navigate = useNavigate();

  const statCards = stats ? [
    { label: 'Total Users', value: stats.users.total, sub: `+${stats.users.new_today} today`, icon: <Users size={22} />, color: 'var(--color-primary)' },
    { label: 'Properties', value: stats.properties.total, sub: `${stats.properties.pending} pending`, icon: <Home size={22} />, color: 'var(--color-success)' },
    { label: 'Lodgings', value: stats.lodgings.total, sub: `${stats.lodgings.pending} pending`, icon: <Hotel size={22} />, color: 'var(--color-accent)' },
    { label: 'Bookings', value: stats.bookings.total, sub: `${stats.bookings.today} today`, icon: <Activity size={22} />, color: 'var(--color-info)' },
  ] : [];

  return (
    <div className="page-content page-enter">
      <div className="container">
        {/* Admin nav */}
        <div style={{ borderBottom: '1px solid var(--color-border)', marginBottom: 28, paddingTop: 16 }}>
          <h1 style={{ fontSize: '1.8rem', marginBottom: 12 }}>Admin Panel</h1>
          <div className="tabs">
            {[
              { to: '/admin', label: 'Dashboard', end: true },
              { to: '/admin/users', label: 'Users' },
              { to: '/admin/properties', label: 'Properties' },
              { to: '/admin/lodgings', label: 'Lodgings' },
              { to: '/admin/marketplace-rollout', label: 'Marketplace Rollout' },
              { to: '/admin/marketplace-catalog', label: 'Marketplace Catalog' },
              { to: '/admin/billing', label: 'Billing records' },
              { to: '/admin/settlements', label: 'Payouts and refunds' },
              { to: '/admin/verifications', label: 'Owner verification' },
              { to: '/admin/reports', label: 'Reports' },
              { to: '/admin/deletion-requests', label: 'Deletion requests' },
              { to: '/admin/logs', label: 'Moderation Logs' },
            ].map(({ to, label, end }) => (
              <NavLink key={to} to={to} end={end} className={({ isActive }) => `tab-btn${isActive ? ' active' : ''}`}>{label}</NavLink>
            ))}
          </div>
        </div>

        {/* Stat cards */}
        <div className="stats-grid" style={{ marginBottom: 28 }}>
          {statsLoading
            ? Array.from({ length: 4 }).map((_, i) => <div key={i} className="skeleton" style={{ height: 110, borderRadius: 14 }} />)
            : statCards.map((card) => (
              <div key={card.label} className="stat-card">
                <div className="stat-card-icon" style={{ background: `${card.color}15`, color: card.color }}>{card.icon}</div>
                <div className="stat-card-value">{formatNumber(card.value)}</div>
                <div className="stat-card-label">{card.label}</div>
                <div style={{ fontSize: '0.78rem', color: 'var(--color-text-faint)', marginTop: 2 }}>{card.sub}</div>
              </div>
            ))}
        </div>

        {/* Quick actions */}
        <div style={{ display: 'flex', gap: 10, flexWrap: 'wrap', marginBottom: 28 }}>
          {(stats?.properties?.pending ?? 0) > 0 && (
            <button className="btn btn-primary btn-sm" onClick={() => navigate('/admin/properties?status=pending')} id="review-properties">
              Review {stats!.properties.pending} Pending {stats!.properties.pending === 1 ? 'Property' : 'Properties'}
            </button>
          )}
          {(stats?.lodgings?.pending ?? 0) > 0 && (
            <button className="btn btn-primary btn-sm" onClick={() => navigate('/admin/lodgings?status=pending')} id="review-lodgings">
              Review {stats!.lodgings.pending} Pending {stats!.lodgings.pending === 1 ? 'Lodging' : 'Lodgings'}
            </button>
          )}
        </div>

        {/* Analytics chart */}
        {analytics && analytics.length > 0 && (
          <div className="card" style={{ padding: 24, marginBottom: 24 }}>
            <div className="section-header">
              <div>
                <div className="section-title">Activity (Last 30 Days)</div>
                <div className="section-subtitle">Properties, bookings, and user signups</div>
              </div>
            </div>
            <ResponsiveContainer width="100%" height={240}>
              <AreaChart data={analytics} margin={{ top: 5, right: 10, left: -20, bottom: 0 }}>
                <defs>
                  <linearGradient id="gradProps" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="5%" stopColor="var(--color-primary)" stopOpacity={0.3} />
                    <stop offset="95%" stopColor="var(--color-primary)" stopOpacity={0} />
                  </linearGradient>
                  <linearGradient id="gradBookings" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="5%" stopColor="var(--color-success)" stopOpacity={0.3} />
                    <stop offset="95%" stopColor="var(--color-success)" stopOpacity={0} />
                  </linearGradient>
                </defs>
                <CartesianGrid strokeDasharray="3 3" stroke="var(--color-border)" />
                <XAxis dataKey="date" tick={{ fontSize: 11, fill: 'var(--color-text-faint)' }} tickLine={false} />
                <YAxis tick={{ fontSize: 11, fill: 'var(--color-text-faint)' }} tickLine={false} axisLine={false} />
                <Tooltip contentStyle={{ background: 'var(--color-surface)', border: '1px solid var(--color-border)', borderRadius: 10, fontSize: 12 }} />
                <Area type="monotone" dataKey="properties" stroke="var(--color-primary)" strokeWidth={2} fill="url(#gradProps)" name="Properties" />
                <Area type="monotone" dataKey="bookings" stroke="var(--color-success)" strokeWidth={2} fill="url(#gradBookings)" name="Bookings" />
              </AreaChart>
            </ResponsiveContainer>
          </div>
        )}
      </div>
    </div>
  );
}
