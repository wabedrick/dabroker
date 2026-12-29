export type ReportType = 'property' | 'lodging' | 'photo' | 'user' | 'message' | 'review';

export const reportLabels: Record<ReportType, string> = {
  property: 'property', lodging: 'lodging', photo: 'photo', user: 'person', message: 'message', review: 'review',
};

export const reportReasons = {
  fraud: 'Fraud or scam',
  misleading: 'Misleading information',
  inappropriate: 'Inappropriate content',
  spam: 'Spam',
  duplicate: 'Duplicate listing',
  harassment: 'Harassment or threats',
  other: 'Something else',
} as const;

export type ReportReason = keyof typeof reportReasons;

/** Moderators need words when no category fits. */
export const canSendReport = (reason: ReportReason | '', details: string) =>
  reason !== '' && (reason !== 'other' || details.trim() !== '');

interface Person { id: number; name: string }

/** The person on the other side of a conversation. */
export const otherPerson = <P extends Person>(people: (P | null | undefined)[], me?: number): P | undefined =>
  people.find((person): person is P => Boolean(person?.id) && person!.id !== me);

export const moderationDecisions = {
  under_review: { label: 'Mark as being reviewed', status: 'under_review', action: 'none' },
  dismiss: { label: 'Dismiss: no rule was broken', status: 'dismissed', action: 'none' },
  resolve: { label: 'Resolve without removing anything', status: 'resolved', action: 'none' },
  remove: { label: 'Remove the content', status: 'resolved', action: 'remove_content' },
  suspend: { label: 'Suspend the account', status: 'resolved', action: 'suspend_account' },
  remove_and_suspend: { label: 'Remove the content and suspend the account', status: 'resolved', action: 'remove_and_suspend' },
} as const;

export type ModerationDecision = keyof typeof moderationDecisions;
