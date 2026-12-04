import assert from 'node:assert/strict';
import test from 'node:test';
import { viewingRequestMessage } from '../src/features/properties/viewingRequest.ts';

const now = new Date(2026, 4, 5, 10);
const proposed = '2026-05-06T15:30';

test('sends a proposed viewing time with the visitor’s timezone and optional notes', () => {
  const request = viewingRequestMessage(proposed, '', now);
  assert.ok(request.includes(Intl.DateTimeFormat().resolvedOptions().timeZone));
  assert.match(request, /Please confirm/);
  assert.equal(viewingRequestMessage(proposed, '  Gate two  ', now), request + '\n\nGate two');
});

test('rejects invalid or elapsed dates and messages over the API limit', () => {
  for (const date of ['', 'invalid', '2026-05-05T10:00', '2026-05-04T12:30']) {
    assert.throws(() => viewingRequestMessage(date, '', now), /future/);
  }
  assert.throws(() => viewingRequestMessage(proposed, 'x'.repeat(1000), now), /Shorten/);
});
