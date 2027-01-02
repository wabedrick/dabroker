/** A page on this site to return to after signing in, or Home for anything else. */
export function returnPath(from: string | null | undefined): string {
  if (!from || !/^\/(?![/\\])/.test(from) || /[\u0000-\u001f\\]/.test(from) || from.startsWith('/auth/')) return '/';
  return from;
}

export const signInPath = (from?: string): string => {
  const back = returnPath(from);
  return back === '/' ? '/auth/login' : `/auth/login?${new URLSearchParams({ from: back })}`;
};
