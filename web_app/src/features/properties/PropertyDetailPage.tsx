import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { Box, Check, Edit, MapPin, MessageSquare, PlayCircle, Trash2, TrendingDown, TrendingUp } from 'lucide-react';
import toast from 'react-hot-toast';
import { propertiesApi } from '@/api/properties';
import { PropertyCard } from '@/components/listings/cards';
import { CheckBadges, DetailTools, LongText, PersonCard, ShareButton } from '@/components/listings/detail';
import Gallery from '@/components/listings/Gallery';
import { RoomCard } from '@/components/listings/RoomCard';
import SaveButton from '@/components/listings/SaveButton';
import Dialog from '@/components/safety/Dialog';
import ReportButton from '@/components/safety/ReportButton';
import PropertyMap from '@/components/shared/PropertyMap';
import { ErrorState } from '@/components/ui/States';
import { validMapCoordinates } from '@/lib/mapCoordinates';
import { useRequireSignIn } from '@/lib/session';
import { capitalize, extractApiError, formatArea, formatDate, formatLocation, formatPrice, formatTimeAgo, getPropertyTypeLabel } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import type { Property } from '@/types';
import { listerRole } from './listerRole';
import { propertyFacts } from './propertyFacts';
import { viewingRequestMessage } from './viewingRequest';

export default function PropertyDetailPage() {
  const { id = '' } = useParams();
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const requireSignIn = useRequireSignIn();
  const user = useAuthStore((state) => state.user);
  const [writing, setWriting] = React.useState(false);

  const { data: property, isLoading, error, refetch } = useQuery({
    queryKey: ['property', id],
    queryFn: () => propertiesApi.show(id),
  });
  const remove = useMutation({
    mutationFn: () => propertiesApi.delete(id),
    onSuccess: () => {
      toast.success('Property deleted.');
      void queryClient.invalidateQueries({ queryKey: ['owner-properties'] });
      navigate('/owner/properties', { replace: true });
    },
    onError: (failure) => toast.error(extractApiError(failure)),
  });
  const availability = useMutation({
    mutationFn: (available: boolean) => {
      const data = new FormData();
      data.append('is_available', available ? '1' : '0');
      return propertiesApi.save(id, data);
    },
    onSuccess: () => { toast.success('Availability updated'); void refetch(); },
    onError: (failure) => toast.error(extractApiError(failure)),
  });

  if (isLoading) return <DetailLoading />;
  if (!property) return <div className="page-content"><div className="container"><ErrorState title="We could not open this property" error={error} retry={() => void refetch()} /></div></div>;

  const mine = !!user && property.owner?.id === user.id;
  const facts = propertyFacts(property.metadata);
  const rent = property.category === 'rent';
  const price = <>{formatPrice(property.price, property.currency)}{rent && property.price != null && <small> / month</small>}</>;
  const history = [...(property.price_history ?? [])].sort((a, b) => Date.parse(b.recorded_at) - Date.parse(a.recorded_at));
  const perUnit = property.price && Number(property.size) > 0
    ? `${property.currency ?? 'USD'} ${new Intl.NumberFormat('en-US').format(Math.round(Number(property.price) / Number(property.size)))} per ${property.size_unit ?? 'unit'}` : null;
  const lastMove = history.length > 1 ? Number(history[0].price) - Number(history[1].price) : 0;
  const overview = [
    ...facts.key,
    { label: 'Type', value: getPropertyTypeLabel(property.type) },
    { label: 'Size', value: property.size != null ? `${formatArea(property.size)} ${property.size_unit ?? ''}` : '' },
    { label: 'Age', value: property.type !== 'land' && property.house_age != null ? `${property.house_age} ${property.house_age === 1 ? 'year' : 'years'}` : '' },
    { label: 'Price per unit', value: perUnit ?? '' },
    { label: 'Last price change', value: lastMove ? `${lastMove > 0 ? 'Up' : 'Down'} ${formatPrice(Math.abs(lastMove), history[0].currency)}` : '' },
    { label: 'Available from', value: property.available_from ? formatDate(property.available_from) : '' },
    { label: 'Listed', value: property.created_at ? formatDate(property.created_at) : '' },
  ].filter(({ value }) => value);

  const contact = mine
    ? <Link className="btn btn-primary" to={`/properties/${property.id}/edit`}><Edit size={18} /> Edit listing</Link>
    : <button type="button" className="btn btn-primary" onClick={() => requireSignIn(() => setWriting(true))}><MessageSquare size={18} /> Contact {rent ? 'host' : 'seller'}</button>;

  return (
    <div className="page-content page-enter">
      <div className="container">
        <DetailTools back="/properties">
          <ShareButton title={property.title} />
          {!mine && <SaveButton kind="property" id={property.id} title={property.title} saved={property.is_favorited} className="icon-btn" />}
          {!mine && <ReportButton type="property" id={property.id} iconOnly />}
          {mine && <button type="button" className="icon-btn" aria-label="Delete property" title="Delete" style={{ color: 'var(--color-danger)' }} disabled={remove.isPending}
            onClick={() => { if (confirm('Delete this property?')) remove.mutate(); }}><Trash2 size={20} /></button>}
        </DetailTools>
        <Gallery media={property.gallery ?? []} title={property.title} kind="property" canReport={!mine} />

        <div className="detail-layout">
          <div>
            <div className="row" style={{ gap: 8, marginBottom: 12 }}>
              <span className="badge badge-primary">{rent ? 'For rent' : 'For sale'}</span>
              {mine && property.status && <span className="badge badge-muted">{capitalize(property.status)}</span>}
              {property.is_available === false && <span className="badge badge-warning">Not available now</span>}
              <CheckBadges checks={property.identity_checks} ownershipReviewed={!!property.verified_at} />
            </div>
            <h1 className="detail-title">{property.title}</h1>
            <p className="row muted" style={{ gap: 6, marginTop: 10 }}><MapPin size={18} aria-hidden="true" />{[property.address, formatLocation(property.city, property.state)].filter(Boolean).join(', ') || 'Location on request'}</p>
            <p className="detail-price" style={{ marginTop: 14 }}>{price}</p>
            {property.updated_at && <p className="small muted">Updated {formatTimeAgo(property.updated_at)}</p>}

            {mine && (
              <label className="notice" style={{ marginTop: 20, alignItems: 'center' }}>
                <div><strong>Available</strong><p className="muted">Turn off when it is taken.</p></div>
                <span className="switch"><input type="checkbox" checked={property.is_available !== false} disabled={availability.isPending} onChange={(event) => availability.mutate(event.target.checked)} /><span className="slider" /></span>
              </label>
            )}

            <section className="detail-section"><h2>At a glance</h2>
              <dl className="fact-grid">{overview.map(({ label, value }) => <div key={label}><dt>{label}</dt><dd>{value}</dd></div>)}</dl>
            </section>
            {property.description && <section className="detail-section"><h2>About this property</h2><LongText text={property.description} /></section>}
            {!!property.amenities?.length && <section className="detail-section"><h2>What it offers</h2>
              <ul className="tick-list">{property.amenities.map((name) => <li key={name}><Check size={18} aria-hidden="true" />{capitalize(name)}</li>)}</ul></section>}
            {facts.rest.length > 0 && <section className="detail-section"><h2>More details</h2>
              <dl className="detail-rows">{facts.rest.map(({ label, value }) => <div key={label}><dt>{label}</dt><dd>{value}</dd></div>)}</dl></section>}
            {!!property.rooms?.length && <section className="detail-section"><h2>Rooms and units</h2>
              <div className="stack">{property.rooms.map((room) => <RoomCard key={room.id} room={room} kind="property" per={rent ? ' / month' : ''} />)}</div></section>}
            {(property.video_url || property.virtual_tour_url) && <section className="detail-section"><h2>See it from home</h2>
              <div className="row">
                {property.video_url && <a className="btn btn-secondary" href={property.video_url} target="_blank" rel="noopener noreferrer"><PlayCircle size={18} /> Watch the video</a>}
                {property.virtual_tour_url && <a className="btn btn-secondary" href={property.virtual_tour_url} target="_blank" rel="noopener noreferrer"><Box size={18} /> Open the 3D tour</a>}
              </div></section>}
            {validMapCoordinates(property.latitude, property.longitude) && <section className="detail-section"><h2>Where it is</h2>
              <PropertyMap lat={property.latitude!} lng={property.longitude!} title={property.title} />
              {!!property.nearby_places?.length && <dl className="detail-rows" style={{ marginTop: 20 }}>{property.nearby_places.map((place) => (
                <div key={`${place.name}-${place.type}`}><dt>{place.name}<span className="small"> · {capitalize(place.type)}</span></dt><dd>{place.distance}</dd></div>))}</dl>}
            </section>}
            {history.length > 1 && <section className="detail-section"><h2>Price history</h2>
              <dl className="detail-rows">{history.map((entry, index) => {
                const change = history[index + 1] ? Number(entry.price) - Number(history[index + 1].price) : 0;
                return <div key={entry.recorded_at}><dt>{formatDate(entry.recorded_at)}</dt><dd className="row" style={{ gap: 8 }}>{formatPrice(entry.price, entry.currency)}
                  {change !== 0 && <span className="small muted row" style={{ gap: 4 }}>{change > 0 ? <TrendingUp size={15} /> : <TrendingDown size={15} />}{change > 0 ? 'up' : 'down'} {formatPrice(Math.abs(change), entry.currency)}</span>}</dd></div>;
              })}</dl></section>}
            {property.owner && <section className="detail-section"><h2>Listed by</h2><PersonCard person={property.owner} role={listerRole(property.category)} mine={mine} /></section>}
          </div>

          <aside className="detail-side as-bar">
            <div className="side-card stack">
              <p className="detail-price">{price}</p>
              {contact}
              {!mine && <p className="small muted">Ask a question or request a free viewing.</p>}
            </div>
          </aside>
        </div>

        {!!property.similar_properties?.length && (
          <section className="home-section"><div className="home-section-title"><h2>Similar properties</h2></div>
            <div className="shelf">{property.similar_properties.slice(0, 4).map((item) => <PropertyCard key={item.id} property={item} />)}</div></section>
        )}
        <div className="action-bar"><div>{price}<small>{property.title}</small></div>{contact}</div>
      </div>
      {writing && <ContactDialog property={property} onClose={() => setWriting(false)} />}
    </div>
  );
}

export function DetailLoading() {
  return <div className="page-content"><div className="container stack" role="status" aria-label="Loading">
    <div className="skeleton" style={{ height: 'clamp(260px, 42vw, 540px)', borderRadius: 24 }} />
    <div className="skeleton" style={{ height: 40, width: '60%' }} /><div className="skeleton" style={{ height: 20, width: '35%' }} />
  </div></div>;
}

function ContactDialog({ property, onClose }: { property: Property; onClose: () => void }) {
  const queryClient = useQueryClient();
  const [viewing, setViewing] = React.useState(false);
  const [time, setTime] = React.useState('');
  const [message, setMessage] = React.useState('');
  const send = useMutation({
    mutationFn: async () => propertiesApi.contact(property.id, { message: viewing ? viewingRequestMessage(time, message) : message.trim() }),
    onSuccess: () => {
      toast.success(viewing ? 'Viewing request sent.' : 'Message sent.');
      void queryClient.invalidateQueries({ queryKey: ['inquiries'] });
      onClose();
    },
  });
  return (
    <Dialog title={`Contact ${property.owner?.name ?? 'the owner'}`} busy={send.isPending} onClose={onClose}>
      <form className="stack" onSubmit={(event) => { event.preventDefault(); send.mutate(); }}>
        <div className="segments" role="group" aria-label="What would you like to do?">
          <button type="button" aria-pressed={!viewing} onClick={() => setViewing(false)}>Ask a question</button>
          <button type="button" aria-pressed={viewing} onClick={() => setViewing(true)}>Request a viewing</button>
        </div>
        {viewing && <label className="form-label">When would you like to visit?<input className="form-control" type="datetime-local" required value={time} onChange={(event) => setTime(event.target.value)} /></label>}
        <label className="form-label">{viewing ? 'Notes (optional)' : 'Your message'}
          <textarea className="form-control" rows={5} maxLength={1000} required={!viewing} value={message} onChange={(event) => setMessage(event.target.value)} /></label>
        {send.isError && <p role="alert" className="form-error">{extractApiError(send.error)}</p>}
        <button type="submit" className="btn btn-primary" disabled={send.isPending || (viewing ? !time : !message.trim())}>{send.isPending ? 'Sending…' : viewing ? 'Request viewing' : 'Send message'}</button>
      </form>
    </Dialog>
  );
}
