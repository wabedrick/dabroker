import type { ProfileUpdate } from '@/types';

export type ProfileFields = { name: string; email: string; phone: string };

export function profileChanges(values: ProfileFields, original: Partial<ProfileFields>, canEditEmail: boolean) {
  const changes: ProfileUpdate = {};
  const errors: Partial<Record<keyof ProfileFields, string>> = {};
  const name = values.name.trim();
  const phone = values.phone.trim();
  const email = values.email.trim();

  if (name !== (original.name ?? '').trim()) {
    changes.name = name;
    if (!name || name.length > 255) errors.name = 'Enter a name of up to 255 characters.';
  }
  if (phone !== (original.phone ?? '').trim()) {
    changes.phone = phone;
    if (!/^\+?[0-9]{7,15}$/.test(phone)) errors.phone = 'Enter 7 to 15 digits, optionally starting with +.';
  }
  if (canEditEmail && email !== (original.email ?? '').trim()) {
    changes.email = email;
    if (email.length > 255 || !/^[^\s@]+@[^\s@]+$/.test(email)) errors.email = 'Enter a valid email address.';
  }
  return { changes, errors };
}
