import React, { Suspense, useEffect, useState } from 'react';
import { mapDirections, mapPoint } from '@/lib/mapCoordinates';

type Props = { lat: number; lng: number; title: string };

const LazyMap = React.lazy(async () => {
  const { MapContainer, TileLayer, Marker, Popup, useMap } = await import('react-leaflet');
  const L = (await import('leaflet')).default;
  // A local marker avoids depending on a second CDN for map pins.
  const icon = L.divIcon({ className: 'dabroker-map-marker',
    html: '<span style="display:block;width:28px;height:28px;border:3px solid white;border-radius:50% 50% 50% 0;background:var(--color-primary,#0B8A6E);transform:rotate(-45deg);box-shadow:0 3px 12px #0003"></span>',
    iconSize: [32, 36], iconAnchor: [16, 36] });

  function Position({ lat, lng }: Props) {
    const map = useMap();
    useEffect(() => { map.setView([lat, lng], 15); map.invalidateSize(); }, [map, lat, lng]);
    return null;
  }
  function Map(props: Props) {
    const [failed, setFailed] = useState(false);
    const [revision, setRevision] = useState(0);
    return <div style={{ position: 'relative', isolation: 'isolate' }}>
      <MapContainer center={[props.lat, props.lng]} zoom={15} minZoom={3} maxZoom={19}
        style={{ height: 300, borderRadius: 20 }} scrollWheelZoom={false}>
        <Position {...props} />
        <TileLayer key={revision} url="https://tile.openstreetmap.org/{z}/{x}/{y}.png"
          attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap contributors</a>'
          eventHandlers={{ tileerror: () => setFailed(true) }} />
        <Marker position={[props.lat, props.lng]} icon={icon}><Popup>{props.title}</Popup></Marker>
      </MapContainer>
      {failed && <div role="status" style={{ position: 'absolute', zIndex: 1000, top: 12, right: 12, left: 64,
        background: 'var(--color-surface)', color: 'var(--color-text)', padding: 12, borderRadius: 12 }}>
        Map tiles unavailable. <button type="button" className="btn btn-sm btn-secondary" onClick={() => { setFailed(false); setRevision(v => v + 1); }}>Retry map</button>
      </div>}
    </div>;
  }
  return { default: Map };
});

class MapBoundary extends React.Component<{ children: React.ReactNode }, { failed: boolean }> {
  state = { failed: false };
  static getDerivedStateFromError() { return { failed: true }; }
  render() {
    if (this.state.failed) return <div role="status" style={{ padding: 24, background: 'var(--color-surface-2)', borderRadius: 20 }}>
      Map unavailable. Directions are still available below.
    </div>;
    return this.props.children;
  }
}

export default function PropertyMap({ lat, lng, title }: Props) {
  const point = mapPoint(lat, lng);
  if (!point) return <p>Map location is not available yet.</p>;
  return <section aria-label={`Map of ${title}`}>
    <MapBoundary key={`${lat},${lng}`}>
      <Suspense fallback={<div className="skeleton" aria-label="Loading map" style={{ height: 300, borderRadius: 20 }} />}>
        <LazyMap lat={point.lat} lng={point.lng} title={title} />
      </Suspense>
    </MapBoundary>
    <a className="btn btn-secondary" style={{ marginTop: 12 }} href={mapDirections(point.lat, point.lng)} target="_blank" rel="noopener noreferrer">Get directions</a>
  </section>;
}
