import { useQuery } from '@tanstack/react-query';
import { safetyApi } from '@/api/safety';

export const usePolicies = () =>
  useQuery({ queryKey: ['policies'], queryFn: safetyApi.policies, staleTime: 60 * 60 * 1000 });

/** Links to the policy pages, opened in a new tab. */
export default function PolicyLinks() {
  const { data } = usePolicies();
  if (!data) return null;
  const pages = [
    [data.links.terms, 'Terms of Service'],
    [data.links.guidelines, 'Community Guidelines'],
    [data.links.privacy, 'Privacy Policy'],
  ];
  return <>{pages.map(([url, title]) => <a key={title} href={url} target="_blank" rel="noopener noreferrer">{title}</a>)}</>;
}
