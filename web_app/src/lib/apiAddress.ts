/**
 * Where the API is. Empty means the same address as the website, which is how
 * development and staging work. In production the API can have its own address,
 * set with VITE_API_ORIGIN when the website is built.
 */
export function readApiOrigin(value: string | undefined): string {
  const address = (value ?? '').trim().replace(/\/+$/, '');
  if (!address) return '';
  let url: URL;
  try {
    url = new URL(address);
  } catch {
    throw new Error('VITE_API_ORIGIN must be a full address, such as https://api.example.com');
  }
  if (url.protocol !== 'https:' || url.origin !== address) {
    throw new Error('VITE_API_ORIGIN must be an https:// address with nothing after the domain');
  }
  return address;
}

export const apiOrigin = readApiOrigin(import.meta.env?.VITE_API_ORIGIN);
