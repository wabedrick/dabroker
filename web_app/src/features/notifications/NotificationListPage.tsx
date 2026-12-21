import { requestReason } from '@/features/bookings/bookingReason';
import React, { useState } from 'react';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { Link, useNavigate } from 'react-router-dom';
import { useAuthStore } from '@/store/authStore';
import { inquiriesApi } from '@/api/inquiries';
import { bookingsApi } from '@/api/bookings';
import { propertiesApi } from '@/api/properties';
import { Settings, MessageCircle, Calendar, Heart, BedDouble, Check, X } from 'lucide-react';
import { formatDate } from '@/lib/utils';
import toast from 'react-hot-toast';
import { Inquiry, Booking, Property } from '@/types';

type NotificationCategory = 'chats' | 'favorites' | 'bookings' | 'reservations';

export default function NotificationListPage() {
  const user = useAuthStore(s => s.user);
  const isHost = user?.roles.includes('host') || false;
  const isSeller = user?.roles.includes('seller') || false;
  const isOwner = isHost || isSeller;

  const categories: NotificationCategory[] = isOwner
    ? ['chats', 'favorites', 'reservations']
    : ['chats', 'bookings', 'favorites'];

  const [activeTab, setActiveTab] = useState<NotificationCategory>(categories[0]);

  return (
    <div className="container" style={{ maxWidth: 800, padding: '2rem 1rem' }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 24 }}>
        <h1 style={{ fontSize: '1.8rem', fontWeight: 700 }}>Notifications</h1>
        <Link to="/notifications/preferences" className="btn btn-ghost btn-icon">
          <Settings size={20} />
        </Link>
      </div>

      <div className="tabs" style={{ display: 'flex', gap: 16, marginBottom: 24, overflowX: 'auto', paddingBottom: 8 }}>
        {categories.map(cat => (
          <button
            key={cat}
            className={`btn ${activeTab === cat ? 'btn-primary' : 'btn-outline'}`}
            onClick={() => setActiveTab(cat)}
            style={{ textTransform: 'capitalize' }}
          >
            {cat}
          </button>
        ))}
      </div>

      <div>
        {activeTab === 'chats' && <ChatsList isOwner={isOwner} />}
        {activeTab === 'favorites' && <FavoritesList isOwner={isOwner} />}
        {activeTab === 'bookings' && <BookingsList />}
        {activeTab === 'reservations' && <ReservationsList />}
      </div>
    </div>
  );
}

// --- Sub-Lists ---

function ChatsList({ isOwner }: { isOwner: boolean }) {
  const { data, isLoading, error } = useQuery({
    queryKey: ['notifications', 'chats', isOwner],
    queryFn: () => isOwner ? inquiriesApi.ownerList().then(r => r.data.data) : inquiriesApi.list().then(r => r.data.data),
  });

  if (isLoading) return <LoadingState />;
  if (error) return <ErrorState />;
  if (!data || data.length === 0) return <EmptyState icon={<MessageCircle size={48} />} message="No chats yet." />;

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      {data.map((inq: Inquiry) => (
        <NotificationCard
          key={inq.public_id}
          icon={<MessageCircle size={20} />}
          title={`Chat: ${inq.conversation_title ?? inq.property?.title ?? 'Enquiry'}`}
          body={inq.last_message?.message ?? inq.subject ?? 'No message'}
          date={inq.created_at ?? new Date().toISOString()}
          link={`/inquiries/${inq.public_id}`}
          isRead={inq.unread_count === 0}
        />
      ))}
    </div>
  );
}

function FavoritesList({ isOwner }: { isOwner: boolean }) {
  const { data, isLoading, error } = useQuery({
    queryKey: ['notifications', 'favorites', isOwner],
    queryFn: () => isOwner ? propertiesApi.interestedBuyers().then(r => r.data.data) : propertiesApi.favoritesList().then(r => r.data.data),
  });

  if (isLoading) return <LoadingState />;
  if (error) return <ErrorState />;
  if (!data || data.length === 0) return <EmptyState icon={<Heart size={48} />} message={isOwner ? "No interested buyers yet." : "No favorites yet."} />;

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      {data.map((item: any) => {
        if (isOwner) {
          // Interested buyer format
          return (
            <NotificationCard
              key={item.id || item.public_id}
              icon={<Heart size={20} />}
              title="New Interested Buyer"
              body={`${item.user?.name ?? 'Someone'} liked ${item.property?.title ?? 'your property'}`}
              date={item.created_at ?? new Date().toISOString()}
              link={`/properties/${item.property?.id}`}
              isRead={true}
            />
          );
        } else {
          // Favorite property format
          const prop = item as Property;
          return (
            <NotificationCard
              key={prop.id}
              icon={<Heart size={20} />}
              title="Favorite Property"
              body={prop.title}
              date={prop.created_at ?? new Date().toISOString()}
              link={`/properties/${prop.id}`}
              isRead={true}
            />
          );
        }
      })}
    </div>
  );
}

function BookingsList() {
  const { data, isLoading, error } = useQuery({
    queryKey: ['notifications', 'bookings'],
    queryFn: () => bookingsApi.list().then(r => r.data.data),
  });

  if (isLoading) return <LoadingState />;
  if (error) return <ErrorState />;
  if (!data || data.length === 0) return <EmptyState icon={<Calendar size={48} />} message="No bookings yet." />;

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      {data.map((booking: Booking) => (
        <NotificationCard
          key={booking.public_id}
          icon={<Calendar size={20} />}
          title={`Booking: ${booking.lodging?.title ?? 'Lodging'}`}
          body={`Status: ${booking.status} (${formatDate(booking.check_in)} - ${formatDate(booking.check_out)})`}
          date={booking.created_at ?? new Date().toISOString()}
          link={`/bookings/${booking.public_id}`}
          isRead={true}
        />
      ))}
    </div>
  );
}

function ReservationsList() {
  const qc = useQueryClient();
  const { data, isLoading, error } = useQuery({
    queryKey: ['notifications', 'reservations'],
    queryFn: () => bookingsApi.hostList().then(r => r.data.data),
  });

  const { mutate: approve } = useMutation({
    mutationFn: bookingsApi.approve,
    onSuccess: () => {
      toast.success('Booking approved');
      qc.invalidateQueries({ queryKey: ['notifications', 'reservations'] });
    },
    onError: () => toast.error('Failed to approve'),
  });

  const { mutate: reject } = useMutation({
    mutationFn: bookingsApi.reject,
    onSuccess: () => {
      toast.success('Booking rejected');
      qc.invalidateQueries({ queryKey: ['notifications', 'reservations'] });
    },
    onError: () => toast.error('Failed to reject'),
  });

  if (isLoading) return <LoadingState />;
  if (error) return <ErrorState />;
  if (!data || data.length === 0) return <EmptyState icon={<BedDouble size={48} />} message="No reservations yet." />;

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      {data.map((booking: Booking) => (
        <NotificationCard
          key={booking.public_id}
          icon={<BedDouble size={20} />}
          title={`Reservation: ${booking.lodging?.title ?? 'Lodging'}`}
          body={`${booking.guest?.name ?? 'Guest'} requested ${formatDate(booking.check_in)} - ${formatDate(booking.check_out)}`}
          date={booking.created_at ?? new Date().toISOString()}
          link={`/bookings/${booking.public_id}`}
          isRead={true}
        >
          {booking.status === 'pending' && (
            <div style={{ display: 'flex', gap: 12, marginTop: 12 }}>
              <button
                className="btn btn-sm btn-outline"
                style={{ flex: 1, borderColor: 'var(--color-danger)', color: 'var(--color-danger)' }}
                onClick={(e) => { e.preventDefault();
                      const reason = requestReason('decline');
                      if (reason) reject({ publicId: booking.public_id, reason });
                    }}
              >
                <X size={16} /> Reject
              </button>
              <button
                className="btn btn-sm btn-primary"
                style={{ flex: 1 }}
                onClick={(e) => { e.preventDefault(); approve(booking.public_id); }}
              >
                <Check size={16} /> Approve
              </button>
            </div>
          )}
        </NotificationCard>
      ))}
    </div>
  );
}

// --- Shared Components ---

function NotificationCard({
  icon, title, body, date, link, isRead, children
}: {
  icon: React.ReactNode, title: string, body: string, date: string, link: string, isRead: boolean, children?: React.ReactNode
}) {
  const navigate = useNavigate();
  return (
    <div
      className="card"
      style={{
        padding: 16,
        cursor: 'pointer',
        borderLeft: isRead ? 'none' : '4px solid var(--color-primary)',
        backgroundColor: isRead ? 'var(--color-surface)' : 'var(--color-surface-2)',
      }}
      onClick={() => navigate(link)}
    >
      <div style={{ display: 'flex', gap: 16, alignItems: 'flex-start' }}>
        <div style={{ padding: 12, borderRadius: '50%', backgroundColor: 'var(--color-primary-faint)', color: 'var(--color-primary)' }}>
          {icon}
        </div>
        <div style={{ flex: 1 }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', marginBottom: 4 }}>
            <h4 style={{ fontWeight: 600, fontSize: '1rem', margin: 0 }}>{title}</h4>
            <span style={{ fontSize: '0.8rem', color: 'var(--color-text-muted)' }}>{new Date(date).toLocaleString()}</span>
          </div>
          <p style={{ margin: 0, color: 'var(--color-text-secondary)', fontSize: '0.9rem' }}>{body}</p>
          {children}
        </div>
      </div>
    </div>
  );
}

function LoadingState() {
  return <div style={{ padding: 40, textAlign: 'center' }}><div className="spinner" /></div>;
}

function ErrorState() {
  return <div style={{ padding: 40, textAlign: 'center', color: 'var(--color-danger)' }}>Failed to load notifications.</div>;
}

function EmptyState({ icon, message }: { icon: React.ReactNode, message: string }) {
  return (
    <div style={{ padding: '60px 20px', textAlign: 'center', color: 'var(--color-text-muted)' }}>
      <div style={{ marginBottom: 16, opacity: 0.5 }}>{icon}</div>
      <p style={{ fontSize: '1.1rem' }}>{message}</p>
    </div>
  );
}
