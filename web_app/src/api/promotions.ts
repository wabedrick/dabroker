import api from '@/lib/axios';

export interface PromotionCatalog {
  property: { public_id: string; title: string; status: string; is_available: boolean };
  country: { currency: string; currency_decimals: number };
  included_boost: { allowance: number; used: number; remaining: number; resets_at: string; duration_days: number; can_reserve: boolean; unavailable_reason: string | null; plan_name: string | null; subscription_ends_at: string | null };
  offers: { code: string; name: string; price_minor: number; terms: { duration_days: number; placement: string } }[];
}
export interface Promotion {
  public_id: string; state: string; starts_at: string; ends_at: string;
  impressions: number | string; views: number | string; enquiries: number | string;
}
export const promotionsApi = {
  catalog: (property: string) => api.get<{ data: PromotionCatalog }>(`/marketplace/properties/${property}/promotion-catalog`).then(response => response.data.data),
  history: (property: string, page: number) => api.get<{ data: Promotion[]; current_page: number; last_page: number }>('/marketplace/promotions', { params: { property, page } }).then(response => response.data),
  reserve: (property: string, idempotencyKey: string, startsAt?: string) => api.post(`/marketplace/properties/${property}/included-boost`, {
    idempotency_key: idempotencyKey, ...(startsAt ? { starts_at: startsAt } : {}),
  }),
};
