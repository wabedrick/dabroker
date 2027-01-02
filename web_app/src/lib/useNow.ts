import React from 'react';

/** The current time, refreshed while the page is open. */
export function useNow(everyMs = 1000): number {
  const [now, setNow] = React.useState(Date.now);
  React.useEffect(() => {
    const clock = window.setInterval(() => setNow(Date.now()), everyMs);
    return () => window.clearInterval(clock);
  }, [everyMs]);
  return now;
}
