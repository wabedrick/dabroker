import React from 'react';
import { useInfiniteQuery, type QueryKey } from '@tanstack/react-query';

interface Page<T> { data: T[]; meta?: { current_page: number; last_page: number }; current_page?: number; last_page?: number }

/** A list that loads its next page when `more` scrolls into view. */
export function useInfiniteList<T>(key: QueryKey, load: (page: number) => Promise<Page<T>>, options: { enabled?: boolean; refetchInterval?: number } = {}) {
  const query = useInfiniteQuery({
    queryKey: key,
    queryFn: ({ pageParam }) => load(pageParam),
    initialPageParam: 1,
    getNextPageParam: (last) => {
      const { current_page = 1, last_page = 1 } = last.meta ?? last;
      return current_page < last_page ? current_page + 1 : undefined;
    },
    ...options,
  });
  const { hasNextPage, isFetchingNextPage, fetchNextPage } = query;
  const [sentinel, more] = React.useState<HTMLElement | null>(null);
  React.useEffect(() => {
    if (!sentinel || !hasNextPage || isFetchingNextPage) return;
    const observer = new IntersectionObserver(([entry]) => { if (entry.isIntersecting) void fetchNextPage(); }, { rootMargin: '400px' });
    observer.observe(sentinel);
    return () => observer.disconnect();
  }, [sentinel, hasNextPage, isFetchingNextPage, fetchNextPage]);
  return { ...query, items: query.data?.pages.flatMap((page) => page.data) ?? [], more };
}
