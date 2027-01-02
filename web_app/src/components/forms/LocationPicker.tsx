import React from 'react';
import L from 'leaflet';
import { LocateFixed, X } from 'lucide-react';
import { MapContainer, Marker, TileLayer, useMap, useMapEvents } from 'react-leaflet';
import toast from 'react-hot-toast';

export interface Point { lat: number; lng: number }
const kampala = { lat: 0.3476, lng: 32.5825 };
const pin = L.divIcon({
  className: '', iconSize: [36, 44], iconAnchor: [18, 42],
  html: '<svg width="36" height="44" viewBox="0 0 36 44"><path d="M18 1C9 1 2 8 2 17c0 11 16 26 16 26s16-15 16-26C34 8 27 1 18 1z" fill="#06604D" stroke="#fff" stroke-width="2"/><circle cx="18" cy="17" r="6" fill="#fff"/></svg>',
});

function Clicks({ onPick }: { onPick: (point: Point) => void }) {
  useMapEvents({ click: ({ latlng }) => { const point = latlng.wrap(); onPick({ lat: point.lat, lng: point.lng }); } });
  return null;
}
function Show({ area }: { area?: Point }) {
  const map = useMap();
  React.useEffect(() => { if (area) map.setView(area, 14); }, [map, area]);
  return null;
}

/** A pin for the listing. The browser's position only moves the map: the owner still places the pin. */
export default function LocationPicker({ value, onChange }: { value: Point | null; onChange: (point: Point | null) => void }) {
  const [area, setArea] = React.useState<Point>();
  const [busy, setBusy] = React.useState(false);
  function locate() {
    if (!navigator.geolocation) { toast.error('Your browser does not share a location. Move the map instead.'); return; }
    setBusy(true);
    navigator.geolocation.getCurrentPosition(
      ({ coords }) => { setBusy(false); setArea({ lat: coords.latitude, lng: coords.longitude }); toast('This is your approximate area. Click the exact place.'); },
      () => { setBusy(false); toast.error('We could not get your location. Move the map instead.'); },
      { enableHighAccuracy: false, timeout: 10000, maximumAge: 300000 },
    );
  }
  return (
    <div className="stack-sm">
      <div className="row spread">
        <span className="small muted">{value ? 'Drag the pin or click the map to correct it.' : 'Click the map where the place is.'}</span>
        <div className="row" style={{ gap: 4 }}>
          <button type="button" className="btn btn-ghost btn-sm" disabled={busy} onClick={locate}><LocateFixed size={16} /> {busy ? 'Finding…' : 'Show my area'}</button>
          {value && <button type="button" className="btn btn-ghost btn-sm" onClick={() => onChange(null)}><X size={16} /> Remove pin</button>}
        </div>
      </div>
      <div className="picker-map">
        <MapContainer center={value ?? kampala} zoom={value ? 15 : 11} minZoom={3} maxZoom={19} scrollWheelZoom={false}>
          <TileLayer url="https://tile.openstreetmap.org/{z}/{x}/{y}.png" attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap contributors</a>' />
          <Clicks onPick={onChange} /><Show area={area} />
          {value && <Marker position={value} icon={pin} draggable alt="Place of the listing" eventHandlers={{ dragend: (event) => { const point = (event.target as L.Marker).getLatLng().wrap(); onChange({ lat: point.lat, lng: point.lng }); } }} />}
        </MapContainer>
      </div>
    </div>
  );
}
