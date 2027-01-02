import React from 'react';
import { useQueries } from '@tanstack/react-query';
import { CheckCircle, Scale } from 'lucide-react';
import { Link, useSearchParams } from 'react-router-dom';
import { propertiesApi } from '@/api/properties';
import ListingPhoto from '@/components/listings/ListingPhoto';
import PageHeader from '@/components/ui/PageHeader';
import { EmptyState, ErrorState, RowsLoading } from '@/components/ui/States';
import { formatArea, formatLocation, formatPrice, formatTimeAgo, getPropertyTypeLabel } from '@/lib/utils';
import type { Property } from '@/types';

export default function ComparePropertiesPage() {
  const [searchParams] = useSearchParams();
  const id1 = searchParams.get('id1');
  const id2 = searchParams.get('id2');

  const results = useQueries({
    queries: [
      {
        queryKey: ['property', id1],
        queryFn: () => propertiesApi.show(id1!),
        enabled: !!id1,
      },
      {
        queryKey: ['property', id2],
        queryFn: () => propertiesApi.show(id2!),
        enabled: !!id2,
      },
    ],
  });

  const isLoading = results.some(r => r.isLoading);
  const isError = results.some(r => r.isError);

  const [p1, p2] = results.map((result) => result.data);
  const frame = (content: React.ReactNode) => <div className="page-content page-enter"><div className="container medium"><PageHeader back="/properties" title="Compare properties" />{content}</div></div>;

  if (!id1 || !id2) return frame(<EmptyState icon={Scale} title="Choose two properties" text="Tap Compare on two properties in the list."><Link className="btn btn-primary" to="/properties">See properties</Link></EmptyState>);
  if (isError) return frame(<ErrorState title="We could not load the properties" error={results.find((result) => result.error)?.error} retry={() => results.forEach((result) => void result.refetch())} />);
  if (isLoading || !p1 || !p2) return frame(<RowsLoading />);

  const rows: [string, (property: Property) => React.ReactNode][] = [
    ['Price', (property) => `${formatPrice(property.price ?? 0, property.currency)}${property.category === 'rent' ? ' / month' : ''}`],
    ['Price per area', formatPricePerSize],
    ['Place', (property) => formatLocation(property.city, property.state) || 'Not given'],
    ['Type', (property) => (property.type ? getPropertyTypeLabel(property.type) : 'Not given')],
    ['Listed', (property) => (property.category === 'rent' ? 'For rent' : 'For sale')],
    ['Area', formatSize],
    ['Bedrooms', (property) => detail(property, 'bedrooms')],
    ['Bathrooms', (property) => detail(property, 'bathrooms')],
    ['Building age', (property) => (property.type !== 'land' && property.house_age ? `${property.house_age} years` : 'Not given')],
    ['Amenities', (property) => property.amenities?.join(', ') || 'None listed'],
    ['Reviewed by DaBroker', (property) => (property.verified_at ? <span className="badge badge-success"><CheckCircle size={14} /> Yes</span> : 'No')],
    ['Updated', (property) => (property.updated_at ? formatTimeAgo(property.updated_at) : 'Not given')],
  ];
  return frame(
    <div className="compare">
      <table>
        <thead><tr><th className="sr-only">Detail</th>{[p1, p2].map((property) => <th key={property.id} scope="col"><Link to={`/properties/${property.id}`}>
          <span className="compare-photo"><ListingPhoto media={property.gallery} kind="property" size={28} /></span>{property.title}</Link></th>)}</tr></thead>
        <tbody>{rows.map(([label, show]) => <tr key={label}><th scope="row">{label}</th><td>{show(p1)}</td><td>{show(p2)}</td></tr>)}</tbody>
      </table>
    </div>);
}

const detail = (property: Property, key: string) => {
  const value = property.metadata?.[key];
  return value == null || value === '' ? 'Not given' : String(value);
};

function formatSize(p: Property) {
  if (!p.size) return 'Not given';
  return `${formatArea(p.size)} ${p.size_unit ?? 'sqft'}`;
}

function formatPricePerSize(p: Property) {
  if (!p.price || !p.size) return 'Not given';
  const val = p.price / p.size;
  return `${formatPrice(val, p.currency)} / ${p.size_unit ?? 'sqft'}`;
}
