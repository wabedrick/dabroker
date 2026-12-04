export function viewingRequestMessage(localTime: string, note: string, now = new Date()): string {
  const visit = new Date(localTime);
  if (!Number.isFinite(visit.getTime()) || visit <= now) {
    throw new Error('Choose a viewing time in the future.');
  }
  const date = visit.toLocaleString(undefined, {
    dateStyle: 'full', timeStyle: 'short',
  });
  const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
  const request = `I would like to view this property on ${date} (${zone}). Please confirm whether this time works.`;
  const message = [request, note.trim()].filter(Boolean).join('\n\n');
  if (message.length > 1000) {
    throw new Error('Shorten your notes so the viewing request fits in one message.');
  }
  return message;
}
