import type { Inquiry } from '../types';

/** The newest message, or the one that opened the conversation. */
export function lastMessage(inquiry: Inquiry): { text: string; at?: string; sender?: number } {
  const newest = [...(inquiry.messages ?? [])].sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at))[0];
  return newest ? { text: newest.message, at: newest.created_at, sender: newest.sender_id }
    : { text: inquiry.message ?? '', at: inquiry.created_at, sender: inquiry.sender?.id };
}

/** Each side has its own "last opened" time. */
export function isUnread(inquiry: Inquiry, me?: number): boolean {
  const last = lastMessage(inquiry);
  if (!last.at || last.sender === me) return false;
  const opened = inquiry.owner?.id === me ? inquiry.read_at : inquiry.buyer_read_at;
  return !opened || Date.parse(opened) < Date.parse(last.at);
}
