import React from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { ArrowLeft, Send } from 'lucide-react';
import { inquiriesApi } from '@/api/inquiries';
import BlockButton from '@/components/safety/BlockButton';
import ReportButton from '@/components/safety/ReportButton';
import { otherPerson } from '@/lib/reporting';
import { useAuthStore } from '@/store/authStore';
import { formatDateTime, getInitials } from '@/lib/utils';

export default function ChatPage() {
  const { id } = useParams<{ id: string }>();
  const navigate = useNavigate();
  const { user } = useAuthStore();
  const qc = useQueryClient();
  const [message, setMessage] = React.useState('');
  const bottomRef = React.useRef<HTMLDivElement>(null);

  const { data: inquiry, isLoading } = useQuery({
    queryKey: ['inquiry', id],
    queryFn: () => inquiriesApi.show(id!).then((r) => r.data.data),
    enabled: !!id,
    refetchInterval: 10_000,
  });

  const messages = inquiry?.messages ?? [];
  const other = otherPerson([inquiry?.sender, inquiry?.owner], user?.id);

  React.useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: 'smooth' });
  }, [messages.length]);

  React.useEffect(() => {
    if (id) inquiriesApi.markRead(id).catch(() => {});
  }, [id]);

  const { mutate: send, isPending } = useMutation({
    mutationFn: () => inquiriesApi.sendMessage(id!, message).then((r) => r.data),
    onSuccess: () => {
      setMessage('');
      qc.invalidateQueries({ queryKey: ['inquiry', id] });
    },
  });

  function handleSend(e: React.FormEvent) {
    e.preventDefault();
    if (!message.trim()) return;
    send();
  }

  return (
    <div className="page-content page-enter" style={{ display: 'flex', flexDirection: 'column', height: 'calc(100dvh - var(--navbar-height))' }}>
      {/* Header */}
      <div style={{ borderBottom: '1px solid var(--color-border)', padding: '14px 20px', display: 'flex', alignItems: 'center', gap: 14, background: 'var(--color-surface)', flexShrink: 0 }}>
        <button className="icon-btn" onClick={() => navigate(-1)}><ArrowLeft size={18} /></button>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
            {inquiry?.conversation_title ?? inquiry?.property?.title ?? 'Inquiry'}
          </div>
          {other && <div style={{ fontSize: '0.8rem', color: 'var(--color-text-muted)' }}>with {other.name}</div>}
        </div>
        {other && <>
          <ReportButton type="user" id={other.id} label={`Report ${other.name}`} iconOnly />
          <BlockButton userId={other.id} name={other.name} />
        </>}
      </div>

      {/* Messages */}
      <div style={{ flex: 1, overflowY: 'auto', padding: '20px', display: 'flex', flexDirection: 'column', gap: 12 }}>
        {isLoading ? (
          <div style={{ display: 'flex', justifyContent: 'center', padding: 40 }}><div className="spinner spinner-lg" /></div>
        ) : messages.length === 0 ? (
          <div className="empty-state" style={{ padding: '40px 20px' }}>
            <div style={{ fontSize: '3rem' }}>💬</div>
            <h3>Start the conversation</h3>
            <p>Send a message to the owner about this property.</p>
          </div>
        ) : (
          messages.map((msg) => {
            const isMine = msg.sender_id === user?.id;
            return (
              <div key={msg.id} style={{ display: 'flex', flexDirection: isMine ? 'row-reverse' : 'row', alignItems: 'flex-end', gap: 8 }}>
                {!isMine && (
                  <div className="avatar avatar-sm" style={{ flexShrink: 0 }}>
                    {msg.sender?.avatar
                      ? <img src={msg.sender.avatar} alt={msg.sender.name} style={{ width: '100%', height: '100%', objectFit: 'cover', borderRadius: '50%' }} />
                      : getInitials(msg.sender?.name)}
                  </div>
                )}
                <div style={{ maxWidth: '72%' }}>
                  <div className={`chat-bubble ${isMine ? 'mine' : 'theirs'}`}>{msg.message}</div>
                  <div style={{ fontSize: '0.72rem', color: 'var(--color-text-faint)', marginTop: 4, textAlign: isMine ? 'right' : 'left' }}>
                    {formatDateTime(msg.created_at)}
                  </div>
                </div>
                {!isMine && <ReportButton type="message" id={msg.id} iconOnly />}
              </div>
            );
          })
        )}
        <div ref={bottomRef} />
      </div>

      {/* Input */}
      <form onSubmit={handleSend} style={{ padding: '12px 16px', borderTop: '1px solid var(--color-border)', background: 'var(--color-surface)', display: 'flex', gap: 10, flexShrink: 0 }}>
        <input
          className="form-control"
          placeholder="Type a message…"
          value={message}
          onChange={(e) => setMessage(e.target.value)}
          onKeyDown={(e) => { if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); if (message.trim()) send(); } }}
          id="chat-input"
          style={{ flex: 1 }}
        />
        <button type="submit" className="btn btn-primary" disabled={!message.trim() || isPending} id="chat-send" style={{ borderRadius: '50%', width: 44, height: 44, padding: 0 }}>
          <Send size={18} />
        </button>
      </form>
    </div>
  );
}
