/** Sits under a list and shows that more is coming. */
export default function LoadMore({ list }: { list: { more: (element: HTMLElement | null) => void; isFetchingNextPage: boolean } }) {
  return <div ref={list.more} style={{ minHeight: 24, display: 'flex', justifyContent: 'center', padding: 16 }}>
    {list.isFetchingNextPage && <div className="spinner spinner-md" role="status" aria-label="Loading more" />}
  </div>;
}
