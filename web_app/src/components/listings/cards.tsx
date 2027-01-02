import React from 'react';
import { Link } from 'react-router-dom';
import { Bath, Bed, Check, Clock, MapPin, Plus, Ruler, Star } from 'lucide-react';
import type { Auction, Lodging, Property } from '@/types';
import { auctionState } from '@/lib/auctionState';
import { timeLeft } from '@/lib/auctionSchedule';
import { formatArea, formatDateTime, formatLocation, formatPrice, getLodgingTypeLabel, getPropertyTypeLabel } from '@/lib/utils';
import ListingPhoto from './ListingPhoto';
import SaveButton from './SaveButton';

/** "Featured", "Sponsored" or "Priority listing", when the owner paid for the place. */
export function paidLabel(property: Property): string | null {
  const label = String(property.metadata?.promotion_label ?? '');
  if (label === 'Featured' || label === 'Sponsored') return label;
  return property.metadata?.subscription_priority === true ? 'Priority listing' : null;
}

function Card({ to, title, photo, pills, price, children, tools }: {
  to: string; title: string; photo: React.ReactNode; pills?: React.ReactNode; price: React.ReactNode; children?: React.ReactNode; tools?: React.ReactNode;
}) {
  return (
    <article className="listing-card">
      <div className="listing-card-photo">{photo}{pills && <div className="photo-pill">{pills}</div>}{tools}</div>
      <div className="listing-card-body">
        <div className="listing-card-price">{price}</div>
        <h3 className="listing-card-title"><Link to={to}>{title}</Link></h3>
        {children}
      </div>
    </article>
  );
}

const Place = ({ children }: { children: string }) => children
  ? <div className="listing-card-line"><MapPin size={14} aria-hidden="true" />{children}</div> : null;

export function PropertyCard({ property, comparing, onCompare }: { property: Property; comparing?: boolean; onCompare?: () => void }) {
  const { bedrooms, bathrooms } = property.metadata ?? {};
  const label = paidLabel(property);
  const count = (value: unknown) => (Number(value) > 0 ? Number(value) : null);
  return (
    <Card to={`/properties/${property.id}`} title={property.title} photo={<ListingPhoto media={property.gallery} kind="property" />}
      pills={<>{label && <span className="promoted">{label}</span>}<span>{property.category === 'rent' ? 'For rent' : 'For sale'}</span></>}
      price={<>{formatPrice(property.price, property.currency)}{property.category === 'rent' && property.price != null && <small> / month</small>}</>}
      tools={<>
        <SaveButton kind="property" id={property.id} title={property.title} saved={property.is_favorited} />
        {onCompare && <button type="button" className="compare-toggle" aria-pressed={comparing} aria-label={`Compare ${property.title}`} onClick={onCompare}>
          {comparing ? <Check size={15} /> : <Plus size={15} />} Compare
        </button>}
      </>}>
      <Place>{formatLocation(property.city, property.state)}</Place>
      <div className="listing-card-facts">
        {count(bedrooms) && <span><Bed size={15} aria-hidden="true" /> {count(bedrooms)} {count(bedrooms) === 1 ? 'bed' : 'beds'}</span>}
        {count(bathrooms) && <span><Bath size={15} aria-hidden="true" /> {count(bathrooms)} {count(bathrooms) === 1 ? 'bath' : 'baths'}</span>}
        {property.size != null && <span><Ruler size={15} aria-hidden="true" /> {formatArea(property.size)} {property.size_unit ?? ''}</span>}
        {!count(bedrooms) && !property.size && <span>{getPropertyTypeLabel(property.type)}</span>}
      </div>
    </Card>
  );
}

export function LodgingCard({ lodging, search = '' }: { lodging: Lodging; search?: string }) {
  const quote = lodging.stay_quote;
  return (
    <Card to={`/lodgings/${lodging.id}${search}`} title={lodging.title} photo={<ListingPhoto media={lodging.media} kind="lodging" />}
      pills={<><span>{getLodgingTypeLabel(lodging.type)}</span>{lodging.host?.is_superhost && <span>Superhost</span>}</>}
      price={quote
        ? <>{formatPrice(quote.total, quote.currency)}<small> for {quote.nights} {quote.nights === 1 ? 'night' : 'nights'}</small></>
        : <>{formatPrice(lodging.price_per_night, lodging.currency)}{lodging.price_per_night != null && <small> / night</small>}</>}
      tools={<SaveButton kind="lodging" id={lodging.id} title={lodging.title} saved={lodging.is_favorited} />}>
      <Place>{formatLocation(lodging.city, lodging.state)}</Place>
      <div className="listing-card-facts">
        {lodging.average_rating != null && lodging.ratings_count
          ? <span><Star size={15} fill="var(--color-accent)" color="var(--color-accent)" aria-hidden="true" /> {lodging.average_rating.toFixed(1)} ({lodging.ratings_count})</span>
          : <span>No reviews yet</span>}
        {lodging.distance != null && <span>{lodging.distance} km away</span>}
      </div>
    </Card>
  );
}

export function AuctionCard({ auction, now }: { auction: Auction; now: number }) {
  const state = auctionState(auction, now);
  const bids = auction.bid_count ?? 0;
  return (
    <Card to={`/auctions/${auction.public_id}`} title={auction.property?.title ?? auction.title ?? 'Auction'}
      photo={<ListingPhoto media={auction.property?.gallery} kind="auction" />}
      pills={<>
        <span className={state === 'live' ? 'live' : undefined}>{{ live: 'Live', upcoming: 'Upcoming', ended: 'Ended' }[state]}</span>
        <span>{bids ? `${bids} ${bids === 1 ? 'bid' : 'bids'}` : 'No bids yet'}</span>
      </>}
      price={<>{formatPrice(auction.current_price ?? auction.starting_price, auction.currency)}<small> {auction.current_price != null && bids ? 'current bid' : 'starting price'}</small></>}>
      <Place>{formatLocation(auction.property?.city, auction.property?.state)}</Place>
      <div className="listing-card-line"><Clock size={14} aria-hidden="true" />
        {state === 'live' ? `Ends in ${timeLeft(auction.end_time, now)}` : state === 'upcoming' ? `Starts ${formatDateTime(auction.start_time)}` : 'Bidding is closed'}
      </div>
    </Card>
  );
}
