export interface BoostPeriod { duration_days: number; resets_at: string; subscription_ends_at: string | null }

export function latestBoostStart(boost: BoostPeriod): Date {
  const reset = new Date(boost.resets_at).getTime() - 1;
  const expiry = boost.subscription_ends_at ? new Date(boost.subscription_ends_at).getTime() - boost.duration_days * 86400000 : reset;
  return new Date(Math.min(reset, expiry));
}

export function localDateTime(date: Date): string {
  return Number.isFinite(date.getTime()) ? new Date(date.getTime() - date.getTimezoneOffset() * 60000).toISOString().slice(0, 16) : '';
}

export function validateBoostStart(value: string, boost: BoostPeriod, now = Date.now()): string | undefined {
  if (!value) return;
  const time = new Date(value).getTime();
  if (!Number.isFinite(time) || time <= now) return 'Choose a future start time.';
  if (time > latestBoostStart(boost).getTime()) return 'Choose a time within this month’s allowance and your subscription period.';
}
