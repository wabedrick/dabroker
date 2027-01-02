import assert from 'node:assert/strict';
import test from 'node:test';
import { isUnread, lastMessage } from '../src/lib/conversation.ts';
import { propertyFacts } from '../src/features/properties/propertyFacts.ts';

const inquiry = {
  message: 'Is it free?', created_at: '2027-01-01T08:00:00Z', sender: { id: 1 }, owner: { id: 2 },
  messages: [{ id: 'a', sender_id: 1, message: 'Is it free?', created_at: '2027-01-01T08:00:00Z' }, { id: 'b', sender_id: 2, message: 'Yes', created_at: '2027-01-01T09:00:00Z' }],
};

test('the newest message is shown, or the one that opened the conversation', () => {
  assert.equal(lastMessage(inquiry).text, 'Yes');
  assert.deepEqual(lastMessage({ ...inquiry, messages: undefined }), { text: 'Is it free?', at: '2027-01-01T08:00:00Z', sender: 1 });
});

test('a conversation is unread only for the person who has not opened the newest message', () => {
  assert.equal(isUnread(inquiry, 2), false);
  assert.equal(isUnread(inquiry, 1), true);
  assert.equal(isUnread({ ...inquiry, read_at: '2027-01-01T10:00:00Z' }, 1), true);
  assert.equal(isUnread({ ...inquiry, buyer_read_at: '2027-01-01T08:30:00Z' }, 1), true);
  assert.equal(isUnread({ ...inquiry, buyer_read_at: '2027-01-01T09:30:00Z' }, 1), false);
});

test('owner answers become headline facts and details without internal fields', () => {
  const { key, rest } = propertyFacts({ bedrooms: 3, furnished: true, promotion_label: 'Featured', owner_identity_verified: true, internal_note: 'x', _raw: 1, empty: ' ', 'road-type': 'Tarmac', pets: null, built_on: '2020-05-01', landmark: 'Near the market' });
  assert.deepEqual(key, [{ label: 'Beds', value: '3' }, { label: 'Furnishing', value: 'Yes' }]);
  assert.deepEqual(rest.map(({ label }) => label), ['Built on', 'Landmark', 'Road type']);
  assert.match(rest[0].value, /2020/);
});

test('stored choices read as words and form bookkeeping stays hidden', () => {
  const { key, rest } = propertyFacts({ land_use: 'mixed_use', title_status: 'not_available', listing_form_version: 2, rent_period: 'monthly' });
  assert.deepEqual(key, []);
  assert.deepEqual(rest, [{ label: 'Land use', value: 'Mixed use' }, { label: 'Title status', value: 'Not available' }]);
});
