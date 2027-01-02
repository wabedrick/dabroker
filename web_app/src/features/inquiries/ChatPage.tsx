import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Link, useParams } from 'react-router-dom';
import { MessageSquare, Send } from 'lucide-react';
import { inquiriesApi } from '@/api/inquiries';
import BlockButton from '@/components/safety/BlockButton';
import ReportButton from '@/components/safety/ReportButton';
import Avatar from '@/components/ui/Avatar';
import { BackButton } from '@/components/ui/PageHeader';
import { EmptyState, ErrorState } from '@/components/ui/States';
import { otherPerson } from '@/lib/reporting';
import { extractApiError, formatDateTime } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';

export default function ChatPage() {
  const { id = '' } = useParams();
  const me = useAuthStore((state) => state.user?.id);
  const queryClient = useQueryClient();
  const [message, setMessage] = React.useState('');
  const bottom = React.useRef<HTMLDivElement>(null);

  const { data: inquiry, isLoading, error, refetch } = useQuery({
    queryKey: ['inquiry', id], queryFn: () => inquiriesApi.show(id).then((r) => r.data.data), refetchInterval: 10_000,
  });
  const messages = inquiry?.messages ?? [];
  const other = otherPerson([inquiry?.sender, inquiry?.owner], me);

  React.useEffect(() => { bottom.current?.scrollIntoView({ block: 'end' }); }, [messages.length]);
  // Opening the conversation, and each new message while it is open, counts as read.
  React.useEffect(() => {
    if (!messages.length) return;
    inquiriesApi.markRead(id).then(() => {
      void queryClient.invalidateQueries({ queryKey: ['inquiries'] });
      void queryClient.invalidateQueries({ queryKey: ['notif-counters'] });
    }, () => {});
  }, [id, messages.length, queryClient]);

  const send = useMutation({
    mutationFn: (text: string) => inquiriesApi.sendMessage(id, text),
    onSuccess: async () => {
      setMessage('');
      await queryClient.invalidateQueries({ queryKey: ['inquiry', id] });
      void queryClient.invalidateQueries({ queryKey: ['inquiries'] });
    },
  });
  const submit = () => { if (message.trim() && !send.isPending) send.mutate(message.trim()); };
  const title = inquiry?.conversation_title ?? inquiry?.property?.title ?? 'Conversation';

  return (
    <div className="chat-page">
      <header className="chat-head">
        <BackButton to="/inquiries" />
        <Avatar name={other?.name} />
        <div className="record-main" style={{ gap: 0 }}>
          <h1 className="one-line" style={{ fontFamily: 'var(--font-sans)', fontSize: '1.05rem', fontWeight: 600 }}>{other?.name ?? title}</h1>
          {inquiry?.property?.id ? <Link className="small one-line" to={`/properties/${inquiry.property.id}`}>{title}</Link> : <span className="small muted one-line">{title}</span>}
        </div>
        {other && <><ReportButton type="user" id={other.id} label={`Report ${other.name}`} iconOnly /><BlockButton userId={other.id} name={other.name} iconOnly /></>}
      </header>

      <div className="chat-scroll" role="log" aria-label="Messages">
        {isLoading ? <div className="spinner spinner-lg" style={{ margin: 'auto' }} role="status" aria-label="Loading" />
          : !inquiry ? <ErrorState title="We could not open this conversation" error={error} retry={() => void refetch()} />
            : messages.length === 0 ? <EmptyState icon={MessageSquare} title="Say hello" text="Your first message starts the conversation." />
              : messages.map((item) => {
                const mine = item.sender_id === me;
                return (
                  <div key={item.id} className={`chat-line${mine ? ' mine' : ''}`}>
                    <div><div className={`chat-bubble ${mine ? 'mine' : 'theirs'}`}>{item.message}</div><time className="small muted" dateTime={item.created_at}>{formatDateTime(item.created_at)}</time></div>
                    {!mine && <ReportButton type="message" id={item.id} iconOnly />}
                  </div>
                );
              })}
        <div ref={bottom} />
      </div>

      {send.isError && <p role="alert" className="form-error" style={{ padding: '8px var(--gutter)' }}>{extractApiError(send.error)}</p>}
      <form className="chat-form" onSubmit={(event) => { event.preventDefault(); submit(); }}>
        <textarea id="chat-input" className="form-control" aria-label="Your message" placeholder="Write a message" rows={1} maxLength={2000} value={message} onChange={(event) => setMessage(event.target.value)}
          onKeyDown={(event) => { if (event.key === 'Enter' && !event.shiftKey && !event.nativeEvent.isComposing) { event.preventDefault(); submit(); } }} />
        <button type="submit" className="btn btn-primary btn-icon" aria-label="Send" disabled={!message.trim() || send.isPending} id="chat-send"><Send size={19} /></button>
      </form>
    </div>
  );
}
