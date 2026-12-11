import React from 'react';
import { useSearchParams, useNavigate } from 'react-router-dom';
import { useQueries } from '@tanstack/react-query';
import { propertiesApi } from '@/api/properties';
import { Property } from '@/types';
import { formatArea, formatPrice, formatLocation } from '@/lib/utils';
import { ArrowLeft, CheckCircle, MapPin } from 'lucide-react';
import { formatDistanceToNow } from 'date-fns';

export default function ComparePropertiesPage() {
  const [searchParams] = useSearchParams();
  const navigate = useNavigate();
  const id1 = searchParams.get('id1');
  const id2 = searchParams.get('id2');

  const results = useQueries({
    queries: [
      {
        queryKey: ['property', id1],
        queryFn: () => propertiesApi.show(id1!).then(r => r.data),
        enabled: !!id1,
      },
      {
        queryKey: ['property', id2],
        queryFn: () => propertiesApi.show(id2!).then(r => r.data),
        enabled: !!id2,
      },
    ],
  });

  const isLoading = results.some(r => r.isLoading);
  const isError = results.some(r => r.isError);

  if (!id1 || !id2) {
    return (
      <div className="container" style={{ padding: '40px 20px', textAlign: 'center' }}>
        <h2>Invalid Comparison</h2>
        <p>Please select two properties to compare.</p>
        <button className="btn btn-primary mt-4" onClick={() => navigate(-1)}>Go Back</button>
      </div>
    );
  }

  if (isLoading) {
    return (
      <div className="container" style={{ padding: '40px 20px', textAlign: 'center' }}>
        <div className="spinner spinner-lg"></div>
        <p style={{ marginTop: 16 }}>Loading properties...</p>
      </div>
    );
  }

  if (isError) {
    return (
      <div className="container" style={{ padding: '40px 20px', textAlign: 'center', color: 'var(--color-danger)' }}>
        <h2>Error loading properties</h2>
        <button className="btn btn-primary mt-4" onClick={() => navigate(-1)}>Go Back</button>
      </div>
    );
  }

  const p1 = results[0].data as Property;
  const p2 = results[1].data as Property;

  if (!p1 || !p2) return null;

  return (
    <div className="container" style={{ maxWidth: 1000, padding: '2rem 1rem' }}>
      <button className="btn btn-ghost btn-sm" style={{ marginBottom: 24 }} onClick={() => navigate(-1)}>
        <ArrowLeft size={16} /> Back to listing
      </button>

      <h1 style={{ fontSize: '1.8rem', fontWeight: 700, marginBottom: 24 }}>Compare Properties</h1>

      <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 24, marginBottom: 32 }}>
        <PropertyHeaderCard property={p1} />
        <PropertyHeaderCard property={p2} />
      </div>

      <div className="card" style={{ overflow: 'hidden' }}>
        <table style={{ width: '100%', borderCollapse: 'collapse', textAlign: 'left' }}>
          <tbody>
            <ComparisonRow label="Price" val1={formatPrice(p1.price ?? 0, p1.currency)} val2={formatPrice(p2.price ?? 0, p2.currency)} />
            <ComparisonRow label="Price / Size" val1={formatPricePerSize(p1)} val2={formatPricePerSize(p2)} />
            <ComparisonRow label="Location" val1={formatLocation(p1.city, p1.state)} val2={formatLocation(p2.city, p2.state)} />
            <ComparisonRow label="Type" val1={p1.type ?? '-'} val2={p2.type ?? '-'} style={{ textTransform: 'capitalize' }} />
            <ComparisonRow label="Listing" val1={formatCategory(p1.category)} val2={formatCategory(p2.category)} />
            <ComparisonRow label="Size" val1={formatSize(p1)} val2={formatSize(p2)} />
            <ComparisonRow label="Built" val1={(p1.type?.toLowerCase() !== 'land' && p1.house_age) ? `${p1.house_age} yrs ago` : '-'} val2={(p2.type?.toLowerCase() !== 'land' && p2.house_age) ? `${p2.house_age} yrs ago` : '-'} />
            <ComparisonRow label="Verified"
              val1={p1.verified_at ? <span style={{ color: 'var(--color-success)', display: 'flex', alignItems: 'center', gap: 4 }}><CheckCircle size={16} /> Yes</span> : 'No'}
              val2={p2.verified_at ? <span style={{ color: 'var(--color-success)', display: 'flex', alignItems: 'center', gap: 4 }}><CheckCircle size={16} /> Yes</span> : 'No'}
            />
            <ComparisonRow label="Updated"
              val1={p1.updated_at ? formatDistanceToNow(new Date(p1.updated_at), { addSuffix: true }) : '-'}
              val2={p2.updated_at ? formatDistanceToNow(new Date(p2.updated_at), { addSuffix: true }) : '-'}
            />
          </tbody>
        </table>
      </div>
    </div>
  );
}

function PropertyHeaderCard({ property }: { property: Property }) {
  const thumb = property.gallery?.[0]?.url;
  return (
    <div className="card" style={{ padding: 16 }}>
      {thumb && (
        <div style={{ width: '100%', height: 160, borderRadius: 8, overflow: 'hidden', marginBottom: 16 }}>
          <img src={thumb} alt={property.title} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
        </div>
      )}
      <h3 style={{ fontSize: '1.2rem', fontWeight: 600, marginBottom: 8, lineHeight: 1.3 }}>{property.title}</h3>
      <div style={{ fontSize: '1.25rem', fontWeight: 700, color: 'var(--color-primary)', marginBottom: 8 }}>
        {formatPrice(property.price ?? 0, property.currency)}
      </div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 4, color: 'var(--color-text-muted)', fontSize: '0.9rem' }}>
        <MapPin size={14} /> {formatLocation(property.city, property.state)}
      </div>
    </div>
  );
}

function ComparisonRow({ label, val1, val2, style }: { label: string, val1: React.ReactNode, val2: React.ReactNode, style?: React.CSSProperties }) {
  return (
    <tr style={{ borderBottom: '1px solid var(--color-border)' }}>
      <td style={{ padding: '16px 20px', fontWeight: 600, color: 'var(--color-text-muted)', width: '25%', borderRight: '1px solid var(--color-border)' }}>
        {label}
      </td>
      <td style={{ padding: '16px 20px', width: '37.5%', borderRight: '1px solid var(--color-border)', ...style }}>
        {val1}
      </td>
      <td style={{ padding: '16px 20px', width: '37.5%', ...style }}>
        {val2}
      </td>
    </tr>
  );
}

function formatSize(p: Property) {
  if (!p.size) return '-';
  return `${formatArea(p.size)} ${p.size_unit ?? 'sqft'}`;
}

function formatCategory(cat?: string) {
  if (!cat) return '-';
  return cat === 'rent' ? 'For Rent' : 'For Sale';
}

function formatPricePerSize(p: Property) {
  if (!p.price || !p.size) return '-';
  const val = p.price / p.size;
  return `${formatPrice(val, p.currency)} / ${p.size_unit ?? 'sqft'}`;
}
