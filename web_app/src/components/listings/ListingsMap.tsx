import React from 'react';
import L from 'leaflet';
import { MapContainer, Marker, TileLayer, useMap, useMapEvents } from 'react-leaflet';
import { mapPoint } from '@/lib/mapCoordinates';
import { mapArea } from '@/lib/browseSearch';

export interface MapListing { id: string; title: string; price: string; lat: unknown; lng: unknown }
type Area = ReturnType<typeof mapArea>;

function priceMarker(listing: MapListing, selected: boolean) {
  const label = document.createElement('span');
  label.className = `map-price${selected ? ' selected' : ''}`;
  label.textContent = listing.price;
  return L.divIcon({ className: '', html: label, iconSize: [0, 0] });
}

function Watch({ points, fit, onMove }: { points: { lat: number; lng: number }[]; fit: boolean; onMove: (area: Area) => void }) {
  const map = useMap();
  const fitted = React.useRef(false);
  const moving = React.useRef(false);
  React.useEffect(() => {
    if (!fit) { fitted.current = false; return; }
    if (fitted.current || points.length === 0) return;
    fitted.current = true;
    moving.current = true;
    map.fitBounds(L.latLngBounds(points), { padding: [48, 48], maxZoom: 14, animate: false });
    moving.current = false;
  }, [map, points, fit]);
  useMapEvents({
    moveend: () => {
      if (moving.current) return;
      const bounds = map.getBounds();
      onMove(mapArea(bounds.getNorth(), bounds.getSouth(), bounds.getEast(), bounds.getWest()));
    },
  });
  return null;
}

/** Listings as price tags on a map. The area on screen can be searched again. */
export default function ListingsMap({ listings, center, selected, onSelect, onSearchArea }: {
  listings: MapListing[]; center?: { lat: number; lng: number }; selected?: string;
  onSelect: (id: string | undefined) => void; onSearchArea: (area: Area) => void;
}) {
  const [area, setArea] = React.useState<Area>();
  const points = React.useMemo(() => listings.flatMap((listing) => {
    const point = mapPoint(listing.lat, listing.lng);
    return point ? [{ listing, ...point }] : [];
  }), [listings]);
  // Kampala, until there is something to show.
  const start = center ?? { lat: 0.3476, lng: 32.5825 };
  return (
    <>
      <MapContainer center={start} zoom={12} minZoom={3} maxZoom={19}>
        <TileLayer url="https://tile.openstreetmap.org/{z}/{x}/{y}.png"
          attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap contributors</a>' />
        <Watch points={points} fit={!center} onMove={setArea} />
        {points.map(({ listing, lat, lng }) => (
          <Marker key={listing.id} position={{ lat, lng }} icon={priceMarker(listing, listing.id === selected)} title={listing.title} alt={`${listing.title}, ${listing.price}`}
            zIndexOffset={listing.id === selected ? 1000 : 0} eventHandlers={{ click: () => onSelect(listing.id) }} />
        ))}
      </MapContainer>
      {area && (
        <button type="button" className="btn btn-primary btn-sm map-search" onClick={() => { onSearchArea(area); setArea(undefined); }}>Search this area</button>
      )}
    </>
  );
}
