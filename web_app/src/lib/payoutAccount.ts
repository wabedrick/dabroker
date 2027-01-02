export type PayoutMethod = 'mobile_money' | 'bank';

/** The same check the server makes, or null when the number is fine. */
export function payoutNumberProblem(method: PayoutMethod, number: string): string | null {
  const clean = number.replace(/[\s-]+/g, '');
  const valid = method === 'mobile_money' ? /^\+?\d{9,15}$/ : /^[A-Za-z0-9]{6,34}$/;
  if (valid.test(clean)) return null;
  return method === 'mobile_money' ? 'Enter a valid phone number' : 'Enter a valid account number';
}
