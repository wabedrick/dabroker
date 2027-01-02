// Utility helpers for the DaBroker web app

export function formatArea(value: number | string | null | undefined): string {
  if (value == null || value === '') return '';
  const area = Number(value);
  return Number.isFinite(area) ? new Intl.NumberFormat('en-US', { maximumFractionDigits: 8 }).format(area) : '';
}

// ─── Currency / number formatting ────────────────────────────────
export function formatPrice(priceValue?: number | string | null, currency = 'USD'): string {
  if (priceValue == null) return 'Price on request';
  const price = typeof priceValue === 'string' ? parseFloat(priceValue) : priceValue;
  if (isNaN(price)) return 'Price on request';

  const compactThresholds = [
    { threshold: 1_000_000_000, suffix: 'B' },
    { threshold: 1_000_000, suffix: 'M' },
    { threshold: 1_000, suffix: 'K' },
  ];

  let displayValue = price;
  let suffix = '';
  for (const { threshold, symbol } of compactThresholds.map((t) => ({
    threshold: t.threshold,
    symbol: t.suffix,
  }))) {
    if (price >= threshold) {
      displayValue = price / threshold;
      suffix = symbol;
      break;
    }
  }

  const formatted = displayValue % 1 === 0
    ? displayValue.toFixed(0)
    : displayValue.toFixed(1).replace(/\.0$/, '');

  const currencySymbols: Record<string, string> = {
    USD: '$', EUR: '€', GBP: '£', UGX: 'UGX ', KES: 'KES ', TZS: 'TZS ',
  };

  const symbol = currencySymbols[currency] ?? `${currency} `;
  return `${symbol}${formatted}${suffix}`;
}

export function formatNumber(nValue?: number | string | null, fractionDigits = 0): string {
  if (nValue == null) return '—';
  const n = typeof nValue === 'string' ? parseFloat(nValue) : nValue;
  if (isNaN(n)) return '—';
  return n.toLocaleString('en-US', {
    minimumFractionDigits: fractionDigits,
    maximumFractionDigits: fractionDigits,
  });
}

// ─── Date helpers ─────────────────────────────────────────────────
export function formatTimeAgo(dateStr?: string | null): string {
  if (!dateStr) return '';
  const date = new Date(dateStr);
  const now = new Date();
  const diffMs = now.getTime() - date.getTime();
  const diffSec = Math.floor(diffMs / 1000);
  const diffMin = Math.floor(diffSec / 60);
  const diffHr = Math.floor(diffMin / 60);
  const diffDay = Math.floor(diffHr / 24);

  if (diffSec < 60) return 'just now';
  if (diffMin < 60) return `${diffMin}m ago`;
  if (diffHr < 24) return `${diffHr}h ago`;
  if (diffDay < 7) return `${diffDay}d ago`;
  return date.toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' });
}

export function formatDate(dateStr?: string | null): string {
  if (!dateStr) return '—';
  return new Date(dateStr).toLocaleDateString('en-US', {
    month: 'short', day: 'numeric', year: 'numeric',
  });
}

export function formatDateTime(dateStr?: string | null): string {
  if (!dateStr) return '—';
  return new Date(dateStr).toLocaleString('en-US', {
    month: 'short', day: 'numeric', year: 'numeric',
    hour: 'numeric', minute: '2-digit',
  });
}

// ─── String helpers ───────────────────────────────────────────────
export function capitalize(str?: string | null): string {
  if (!str) return '';
  return str.charAt(0).toUpperCase() + str.slice(1).replace(/_/g, ' ');
}

export function getInitials(name?: string | null): string {
  if (!name) return '?';
  return name
    .split(' ')
    .slice(0, 2)
    .map((n) => n[0]?.toUpperCase() ?? '')
    .join('');
}

export function formatLocation(city?: string | null, state?: string | null, country?: string | null): string {
  return [city, state, country].filter(Boolean).join(', ');
}

// ─── Property helpers ─────────────────────────────────────────────
export function getLodgingTypeLabel(type?: string | null): string {
  const map: Record<string, string> = {
    hotel: 'Hotel', hostel: 'Hostel', resort: 'Resort',
    lodge: 'Lodge', apartment: 'Apartment', villa: 'Villa',
    guest_house: 'Guest House', guesthouse: 'Guest House',
    campsite: 'Campsite', bnb: 'B&B',
  };
  return map[type?.toLowerCase() ?? ''] ?? capitalize(type);
}

export function getPropertyTypeLabel(type?: string | null): string {
  const map: Record<string, string> = {
    house: 'House', apartment: 'Apartment', land: 'Land', office: 'Office',
    commercial: 'Commercial', shop: 'Shop', warehouse: 'Warehouse',
    bank_property: 'Bank Property', studio: 'Studio',
  };
  return map[type?.toLowerCase() ?? ''] ?? capitalize(type);
}

export function getBookingStatusColor(status?: string): string {
  const map: Record<string, string> = {
    pending: 'badge-warning',
    confirmed: 'badge-success',
    rejected: 'badge-danger',
    cancelled: 'badge-muted',
    completed: 'badge-info',
  };
  return map[status ?? ''] ?? 'badge-muted';
}

// ─── API error extractor ──────────────────────────────────────────
export function extractApiError(error: unknown): string {
  if (error && typeof error === 'object' && 'response' in error) {
    const response = (error as { response?: { data?: { message?: string; errors?: Record<string, string[]> } } }).response;
    const data = response?.data;
    if (data?.errors) {
      return Object.values(data.errors).flat().join('. ');
    }
    if (data?.message) return data.message;
    if (response) return 'DaBroker is not answering properly. Please try again in a moment.';
  }
  if (error && typeof error === 'object' && 'isAxiosError' in error) return 'Could not reach DaBroker. Check your internet connection and try again.';
  if (error instanceof Error) return error.message;
  return 'An unexpected error occurred';
}
