import React, { Suspense } from 'react';

const MapContainer = React.lazy(async () => {
  const { MapContainer, TileLayer, Marker, Popup } = await import('react-leaflet');
  const L = (await import('leaflet')).default;

  // Fix default marker icon
  delete (L.Icon.Default.prototype as unknown as Record<string, unknown>)._getIconUrl;
  L.Icon.Default.mergeOptions({
    iconRetinaUrl: 'https://unpkg.com/leaflet@1/dist/images/marker-icon-2x.png',
    iconUrl: 'https://unpkg.com/leaflet@1/dist/images/marker-icon.png',
    shadowUrl: 'https://unpkg.com/leaflet@1/dist/images/marker-shadow.png',
  });

  function Map({ lat, lng, title }: { lat: number; lng: number; title: string }) {
    return (
      <MapContainer
        center={[lat, lng]}
        zoom={15}
        style={{ height: 300, borderRadius: 12 }}
        scrollWheelZoom={false}
      >
        <TileLayer
          attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>'
          url="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png"
        />
        <Marker position={[lat, lng]}>
          <Popup>{title}</Popup>
        </Marker>
      </MapContainer>
    );
  }
  return { default: Map };
});

export default function PropertyMap({ lat, lng, title }: { lat: number; lng: number; title: string }) {
  return (
    <Suspense fallback={<div className="skeleton" style={{ height: 300, borderRadius: 12 }} />}>
      <MapContainer lat={lat} lng={lng} title={title} />
    </Suspense>
  );
}
