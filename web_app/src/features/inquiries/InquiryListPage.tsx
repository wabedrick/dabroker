import React from 'react';
import { useInfiniteQuery } from '@tanstack/react-query';
import { useNavigate } from 'react-router-dom';
import { MessageSquare, ChevronRight } from 'lucide-react';
import { inquiriesApi } from '@/api/inquiries';
import { useAuthStore } from '@/store/authStore';
import { formatTimeAgo } from '@/lib/utils';

export default function InquiryListPage() {
  const navigate = useNavigate();
  const { isOwner } = useAuthStore();
  const [tab, setTab] = React.useState<'buyer' | 'owner'>('buyer');

  const { data: buyerData, isLoading: buyerLoading } = useInfiniteQuery({
    queryKey: ['inquiries-buyer'],
    queryFn: ({ pageParam = 1 }) => inquiriesApi.list({ page: pageParam as number }).then((r) => r.data),
    getNextPageParam: (last) => last.meta.current_page < last.meta.last_page ? last.meta.current_page + 1 : undefined,
    initialPageParam: 1,
    enabled: tab === 'buyer',
  });

  const { data: ownerData, isLoading: ownerLoading } = useInfiniteQuery({
    queryKey: ['inquiries-owner'],
    queryFn: ({ pageParam = 1 }) => inquiriesApi.ownerList({ page: pageParam as number }).then((r) => r.data),
    getNextPageParam: (last) => last.meta.current_page < last.meta.last_page ? last.meta.current_page + 1 : undefined,
    initialPageParam: 1,
    enabled: tab === 'owner',
  });

  const items = tab === 'buyer'
    ? (buyerData?.pages.flatMap((p) => p.data) ?? [])
    : (ownerData?.pages.flatMap((p) => p.data) ?? []);
  const loading = tab === 'buyer' ? buyerLoading : ownerLoading;

  return (
    <div className="page-content page-enter">
      <div className="container" style={{ maxWidth: 700 }}>
        <div style={{ padding: '24px 0 20px' }}>
          <h1 style={{ fontSize: '1.8rem' }}>Messages</h1>
        </div>

        {isOwner() && (
          <div className="tabs" style={{ marginBottom: 24 }}>
            <button className={`tab-btn${tab === 'buyer' ? ' active' : ''}`} onClick={() => setTab('buyer')}>As Buyer</button>
            <button className={`tab-btn${tab === 'owner' ? ' active' : ''}`} onClick={() => setTab('owner')}>As Owner</button>
          </div>
        )}

        {loading ? (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            {Array.from({ length: 5 }).map((_, i) => <div key={i} className="skeleton" style={{ height: 80, borderRadius: 12 }} />)}
          </div>
        ) : items.length === 0 ? (
          <div className="empty-state">
            <div className="empty-state-icon"><MessageSquare size={32} /></div>
            <h3>No messages yet</h3>
            <p>Inquiries about properties will appear here.</p>
          </div>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
            {items.map((inquiry) => {
              const last = inquiry.last_message;
              const hasUnread = (inquiry.unread_count ?? 0) > 0;
              return (
                <div
                  key={inquiry.public_id}
                  className="card"
                  style={{ padding: 16, cursor: 'pointer', display: 'flex', alignItems: 'center', gap: 14, transition: 'var(--transition-fast)' }}
                  onClick={() => navigate(`/inquiries/${inquiry.public_id}`)}
                >
                  <div style={{ width: 44, height: 44, borderRadius: '50%', background: 'var(--color-primary-muted)', display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--color-primary)', flexShrink: 0 }}>
                    <MessageSquare size={20} />
                  </div>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 3 }}>
                      <div style={{ fontWeight: hasUnread ? 700 : 500, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                        {inquiry.property?.title ?? inquiry.subject ?? 'Inquiry'}
                      </div>
                      <span style={{ fontSize: '0.75rem', color: 'var(--color-text-faint)', flexShrink: 0 }}>{formatTimeAgo(inquiry.updated_at)}</span>
                    </div>
                    <div style={{ fontSize: '0.85rem', color: 'var(--color-text-muted)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                      {last?.message ?? 'No messages yet'}
                    </div>
                  </div>
                  {hasUnread && (
                    <span style={{ width: 20, height: 20, borderRadius: '50%', background: 'var(--color-primary)', color: '#fff', fontSize: '0.7rem', fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
                      {inquiry.unread_count}
                    </span>
                  )}
                  <ChevronRight size={16} style={{ color: 'var(--color-text-faint)', flexShrink: 0 }} />
                </div>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
}
