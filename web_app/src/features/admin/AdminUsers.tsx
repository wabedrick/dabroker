import React from 'react';
import { useInfiniteQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { Search, Ban, CheckCircle, Trash2, Shield } from 'lucide-react';
import { adminApi } from '@/api/admin';
import { formatDate, getInitials } from '@/lib/utils';
import toast from 'react-hot-toast';
import type { User } from '@/types';

export default function AdminUsers() {
  const qc = useQueryClient();
  const [search, setSearch] = React.useState('');
  const [debouncedSearch, setDebouncedSearch] = React.useState('');
  const observerRef = React.useRef<HTMLDivElement>(null);

  React.useEffect(() => {
    const t = setTimeout(() => setDebouncedSearch(search), 400);
    return () => clearTimeout(t);
  }, [search]);

  const { data, fetchNextPage, hasNextPage, isFetchingNextPage, isLoading, refetch } = useInfiniteQuery({
    queryKey: ['admin-users', debouncedSearch],
    queryFn: ({ pageParam = 1 }) => adminApi.listUsers({ page: pageParam as number, search: debouncedSearch || undefined }).then((r) => r.data),
    getNextPageParam: (last) => last.meta.current_page < last.meta.last_page ? last.meta.current_page + 1 : undefined,
    initialPageParam: 1,
  });

  React.useEffect(() => {
    const el = observerRef.current;
    if (!el) return;
    const obs = new IntersectionObserver(([e]) => { if (e.isIntersecting && hasNextPage && !isFetchingNextPage) fetchNextPage(); }, { threshold: 0.1 });
    obs.observe(el);
    return () => obs.disconnect();
  }, [hasNextPage, isFetchingNextPage, fetchNextPage]);

  const { mutate: ban } = useMutation({
    mutationFn: (id: number) => adminApi.banUser(id),
    onSuccess: () => { toast.success('User banned'); qc.invalidateQueries({ queryKey: ['admin-users'] }); },
    onError: () => toast.error('Failed'),
  });

  const { mutate: activate } = useMutation({
    mutationFn: (id: number) => adminApi.activateUser(id),
    onSuccess: () => { toast.success('User activated'); qc.invalidateQueries({ queryKey: ['admin-users'] }); },
    onError: () => toast.error('Failed'),
  });

  const { mutate: deleteUser } = useMutation({
    mutationFn: (id: number) => adminApi.deleteUser(id),
    onSuccess: () => { toast.success('User deleted'); qc.invalidateQueries({ queryKey: ['admin-users'] }); },
    onError: () => toast.error('Failed'),
  });

  const all = data?.pages.flatMap((p) => p.data) ?? [];

  return (
    <div className="page-content page-enter">
      <div className="container">
        <div style={{ padding: '16px 0 20px', display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: 12 }}>
          <h2 style={{ fontSize: '1.4rem' }}>Users</h2>
          <div className="search-bar" style={{ maxWidth: 320 }}>
            <Search size={16} style={{ color: 'var(--color-text-faint)', flexShrink: 0 }} />
            <input placeholder="Search users…" value={search} onChange={(e) => setSearch(e.target.value)} id="users-search" />
          </div>
        </div>

        <div className="card" style={{ overflow: 'hidden' }}>
          <div style={{ overflowX: 'auto' }}>
            <table style={{ width: '100%', borderCollapse: 'collapse', fontSize: '0.9rem' }}>
              <thead>
                <tr style={{ borderBottom: '1px solid var(--color-border)', background: 'var(--color-surface-2)' }}>
                  {['User', 'Roles', 'Joined', 'Status', 'Actions'].map((h) => (
                    <th key={h} style={{ padding: '12px 16px', textAlign: 'left', fontWeight: 600, fontSize: '0.78rem', textTransform: 'uppercase', letterSpacing: '0.06em', color: 'var(--color-text-muted)', whiteSpace: 'nowrap' }}>{h}</th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {isLoading
                  ? Array.from({ length: 8 }).map((_, i) => (
                    <tr key={i}><td colSpan={5} style={{ padding: '14px 16px' }}><div className="skeleton" style={{ height: 14, width: '80%' }} /></td></tr>
                  ))
                  : all.map((user: User, i) => (
                    <tr key={user.id} style={{ borderBottom: i < all.length - 1 ? '1px solid var(--color-border-subtle)' : 'none' }}>
                      <td style={{ padding: '12px 16px' }}>
                        <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                          <div className="avatar avatar-sm">{user.avatar ? <img src={user.avatar} alt={user.name} style={{ width: '100%', height: '100%', objectFit: 'cover', borderRadius: '50%' }} /> : getInitials(user.name)}</div>
                          <div>
                            <div style={{ fontWeight: 600 }}>{user.name}</div>
                            <div style={{ fontSize: '0.78rem', color: 'var(--color-text-muted)' }}>{user.email ?? user.phone}</div>
                          </div>
                        </div>
                      </td>
                      <td style={{ padding: '12px 16px' }}>
                        <div style={{ display: 'flex', gap: 4, flexWrap: 'wrap' }}>
                          {user.roles.map((r) => <span key={r} className="badge badge-primary" style={{ textTransform: 'capitalize', fontSize: '0.7rem' }}>{r}</span>)}
                        </div>
                      </td>
                      <td style={{ padding: '12px 16px', color: 'var(--color-text-muted)', whiteSpace: 'nowrap' }}>{formatDate(user.created_at)}</td>
                      <td style={{ padding: '12px 16px' }}>
                        <span className={`badge ${user.is_banned ? 'badge-danger' : 'badge-success'}`}>{user.is_banned ? 'Banned' : 'Active'}</span>
                      </td>
                      <td style={{ padding: '12px 16px' }}>
                        <div style={{ display: 'flex', gap: 6 }}>
                          {user.is_banned
                            ? <button className="icon-btn" style={{ color: 'var(--color-success)' }} onClick={() => activate(user.id)} title="Activate" id={`activate-${user.id}`}><CheckCircle size={16} /></button>
                            : <button className="icon-btn" style={{ color: 'var(--color-warning)' }} onClick={() => { if (confirm(`Ban ${user.name}?`)) ban(user.id); }} title="Ban" id={`ban-${user.id}`}><Ban size={16} /></button>}
                          <button className="icon-btn" style={{ color: 'var(--color-danger)' }} onClick={() => { if (confirm(`Delete ${user.name}? This is irreversible.`)) deleteUser(user.id); }} title="Delete" id={`delete-user-${user.id}`}><Trash2 size={16} /></button>
                        </div>
                      </td>
                    </tr>
                  ))}
              </tbody>
            </table>
          </div>
        </div>

        {all.length === 0 && !isLoading && (
          <div className="empty-state"><h3>No users found</h3></div>
        )}

        <div ref={observerRef} style={{ height: 40 }}>
          {isFetchingNextPage && <div style={{ display: 'flex', justifyContent: 'center', padding: 16 }}><div className="spinner spinner-md" /></div>}
        </div>
      </div>
    </div>
  );
}
