export interface NotificationTarget { kind: string; id: string }

/** The page a notification opens, or null when the website has none for it. */
export function notificationPath(target: NotificationTarget | null | undefined): string | null {
  if (!target?.kind) return null;
  const id = encodeURIComponent(target.id ?? '');
  const withId: Record<string, string> = {
    booking: '/bookings/', inquiry: '/inquiries/', property: '/properties/', lodging: '/lodgings/', auction: '/auctions/',
  };
  if (withId[target.kind]) return id ? withId[target.kind] + id : null;
  return ({
    verification: '/profile/verification',
    organization: '/organizations',
    verification_review: '/admin/verifications',
    property_review: '/admin/properties',
    lodging_review: '/admin/lodgings',
    deletion_review: '/admin/deletion-requests',
    report: '/admin/reports',
  } as Record<string, string>)[target.kind] ?? null;
}
