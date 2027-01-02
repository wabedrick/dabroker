import React from 'react';
import { MessageSquare } from 'lucide-react';
import { Link } from 'react-router-dom';
import { inquiriesApi } from '@/api/inquiries';
import Avatar from '@/components/ui/Avatar';
import LoadMore from '@/components/ui/LoadMore';
import PageHeader from '@/components/ui/PageHeader';
import { EmptyState, ErrorState, RowsLoading } from '@/components/ui/States';
import { isUnread, lastMessage } from '@/lib/conversation';
import { otherPerson } from '@/lib/reporting';
import { useInfiniteList } from '@/lib/useInfiniteList';
import { formatTimeAgo } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import type { Inquiry } from '@/types';

const sides = { all: 'All', sent: 'Sent', received: 'Received' };
type Side = keyof typeof sides;

export default function InquiryListPage() {
  const me = useAuthStore((state) => state.user?.id);
  const isOwner = useAuthStore((state) => state.isOwner)();
  const [side, setSide] = React.useState<Side>('all');
  const list = useInfiniteList<Inquiry>(['inquiries'], (page) => inquiriesApi.list({ page }).then((r) => r.data), { refetchInterval: 30_000 });
  const shown = list.items.filter((inquiry) => side === 'all' || (inquiry.owner?.id === me) === (side === 'received'));
  return (
    <div className="page-content page-enter"><div className="container narrow">
      <PageHeader title="Messages" />
      {isOwner && <div className="segments" role="group" aria-label="Which messages" style={{ marginBottom: 20 }}>
        {(Object.keys(sides) as Side[]).map((key) => <button key={key} type="button" aria-pressed={side === key} onClick={() => setSide(key)}>{sides[key]}</button>)}
      </div>}
      {list.isLoading ? <RowsLoading height={84} />
        : list.isError && list.items.length === 0 ? <ErrorState title="We could not load your messages" error={list.error} retry={() => void list.refetch()} />
          : shown.length === 0 && !list.hasNextPage ? <EmptyState icon={MessageSquare} title="No messages yet" text="Write to an owner from a property page, or to a host from your booking." />
            : <div className="stack-sm">{shown.map((inquiry) => {
              const other = otherPerson([inquiry.sender, inquiry.owner], me);
              const last = lastMessage(inquiry);
              const unread = isUnread(inquiry, me);
              return (
                <Link key={inquiry.public_id} className={`record${unread ? ' unread' : ''}`} style={{ flexWrap: 'nowrap' }} to={`/inquiries/${inquiry.public_id}`}>
                  <Avatar name={other?.name} />
                  <span className="record-main">
                    <span className="row spread" style={{ flexWrap: 'nowrap' }}><strong className="one-line">{other?.name ?? 'Conversation'}</strong><span className="small muted" style={{ whiteSpace: 'nowrap' }}>{formatTimeAgo(last.at)}</span></span>
                    <span className="small one-line">{inquiry.conversation_title ?? inquiry.property?.title}</span>
                    <span className="small muted one-line">{last.sender === me && 'You: '}{last.text}{unread && <span className="sr-only"> (unread)</span>}</span>
                  </span>
                </Link>
              );
            })}</div>}
      <LoadMore list={list} />
    </div></div>
  );
}
