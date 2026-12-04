import assert from 'node:assert/strict';
import test from 'node:test';
import { profileChanges } from '../src/features/profile/profileChanges.ts';

const original = { name: 'Pat', email: '', phone: '0700 000 000' };

test('a name change omits a missing email and a legacy phone', () => {
  assert.deepEqual(profileChanges({ ...original, name: ' Pat K ' }, original, false), {
    changes: { name: 'Pat K' }, errors: {},
  });
});

test('unchanged and whitespace-only edits produce an empty update', () => {
  assert.deepEqual(profileChanges({ ...original, phone: ' 0700 000 000 ' }, original, true), {
    changes: {}, errors: {},
  });
});

test('only a super admin can submit an email change', () => {
  const values = { ...original, email: ' pat@example.org ' };
  assert.deepEqual(profileChanges(values, original, false), { changes: {}, errors: {} });
  assert.deepEqual(profileChanges(values, original, true), {
    changes: { email: 'pat@example.org' }, errors: {},
  });
});

test('rejects malformed and cleared contacts when edited', () => {
  const existing = { ...original, email: 'old@example.org' };
  for (const phone of ['', '123456', '1234567890123456', '123 4567']) {
    assert.ok(profileChanges({ ...existing, phone }, existing, false).errors.phone);
  }
  for (const email of ['', 'example.org']) {
    assert.ok(profileChanges({ ...existing, email }, existing, true).errors.email);
  }
});

test('phone updates accept local and international formats at the length limits', () => {
  for (const phone of ['1234567', '+123456789012345']) {
    assert.deepEqual(profileChanges({ ...original, phone }, original, false), {
      changes: { phone }, errors: {},
    });
  }
});
