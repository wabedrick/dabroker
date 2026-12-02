import React from 'react';
import { useInfiniteQuery } from '@tanstack/react-query';
import { adminApi } from '@/api/admin';
import { formatDateTime } from '@/lib/utils';

export default function AdminLogs() {
  const observerRef = React.useRef<HTMLDivElement>(null);

  const { data, fetchNextPage, hasNextPage, isFetchingNextPage, isLoading } = useInfiniteQuery({
    queryKey: ['admin-logs'],
    queryFn: ({ pageParam = 1 }) => adminApi.listLogs({ page: pageParam as number }).then((r) => r.data),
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

  const all = data?.pages.flatMap((p) => p.data) ?? [];

  const actionColors: Record<string, string> = {
    approve: 'badge-success',
    reject: 'badge-danger',
    ban: 'badge-danger',
    activate: 'badge-success',
    delete: 'badge-danger',
  };

  return (
    <div className="page-content page-enter">
      <div className="container">
        <div style={{ padding: '16px 0 20px' }}>
          <h2 style={{ fontSize: '1.4rem' }}>Moderation Logs</h2>
          <p style={{ color: 'var(--color-text-muted)', marginTop: 4 }}>Record of all moderation actions taken</p>
        </div>

        <div className="card" style={{ overflow: 'hidden' }}>
          {isLoading ? (
            Array.from({ length: 8 }).map((_, i) => (
              <div key={i} style={{ padding: '12px 16px', borderBottom: '1px solid var(--color-border-subtle)', display: 'flex', gap: 12 }}>
                <div className="skeleton" style={{ width: 80, height: 14 }} />
                <div className="skeleton" style={{ flex: 1, height: 14 }} />
                <div className="skeleton" style={{ width: 120, height: 14 }} />
              </div>
            ))
          ) : all.length === 0 ? (
            <div className="empty-state" style={{ padding: '40px 20px' }}>
              <h3>No moderation logs</h3>
            </div>
          ) : (
            all.map((log, i) => (
              <div key={log.id} style={{ padding: '14px 16px', borderBottom: i < all.length - 1 ? '1px solid var(--color-border-subtle)' : 'none', display: 'flex', alignItems: 'center', gap: 14, flexWrap: 'wrap' }}>
                <span className={`badge ${actionColors[log.action] ?? 'badge-muted'}`} style={{ textTransform: 'capitalize', flexShrink: 0 }}>{log.action}</span>
                <div style={{ flex: 1, minWidth: 200 }}>
                  <span style={{ fontWeight: 500 }}>{log.target_type}</span>
                  <span style={{ color: 'var(--color-text-muted)', fontSize: '0.85rem' }}> #{log.target_id}</span>
                  {log.notes && <span style={{ color: 'var(--color-text-muted)', fontSize: '0.85rem' }}> — {log.notes}</span>}
                </div>
                <div style={{ fontSize: '0.82rem', color: 'var(--color-text-faint)', textAlign: 'right' }}>
                  <div>{log.moderator?.name ?? 'System'}</div>
                  <div>{formatDateTime(log.created_at)}</div>
                </div>
              </div>
            ))
          )}
        </div>

        <div ref={observerRef} style={{ height: 40 }}>
          {isFetchingNextPage && <div style={{ display: 'flex', justifyContent: 'center', padding: 16 }}><div className="spinner spinner-md" /></div>}
        </div>
      </div>
    </div>
  );
}
