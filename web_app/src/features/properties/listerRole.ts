/** What the lister is for this listing, whatever role they signed up with. */
export function listerRole(category?: string): string | null {
  if (category === 'rent') return 'Host';
  if (category === 'sale') return 'Seller';
  return null;
}
