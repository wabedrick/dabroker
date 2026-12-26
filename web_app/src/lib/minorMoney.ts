/** Formats a whole number of minor units, such as cents, without floating-point rounding. */
export function formatMinor(amount: number, currency: string, decimals: number): string {
  const digits = String(amount).padStart(decimals + 1, '0');
  const whole = digits.slice(0, digits.length - decimals).replace(/\B(?=(\d{3})+$)/g, ',');
  return `${currency} ${whole}${decimals ? `.${digits.slice(-decimals)}` : ''}`;
}
