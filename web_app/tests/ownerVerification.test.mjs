import test from 'node:test';
import assert from 'node:assert/strict';
import axios from 'axios';
import { submitOwnerVerification } from '../src/features/profile/ownerVerification.ts';

test('owner evidence stays multipart despite shared JSON defaults and is not tied to a property', async () => {
  let captured;
  const client = axios.create({
    headers: { 'Content-Type': 'application/json' },
    adapter: async config => {
      captured = config;
      return { data: {}, status: 201, statusText: 'Created', headers: {}, config };
    },
  });
  const file = new File(['%PDF-1.4\nowner identity evidence'], 'owner.pdf', { type: 'application/pdf' });
  await submitOwnerVerification(client, 'v2', [file]);
  assert.ok(captured.data instanceof FormData, 'evidence must not be serialized to JSON');
  assert.match(captured.headers.get('Content-Type'), /multipart\/form-data/);
  assert.equal(captured.data.get('kind'), 'identity');
  assert.equal(captured.data.get('subject'), null);
  assert.equal(captured.data.get('consent'), '1');
  assert.equal(captured.data.get('consent_version'), 'v2');
  const [uploaded] = captured.data.getAll('documents[]');
  assert.equal(uploaded.name, 'owner.pdf');
  assert.equal(await uploaded.text(), await file.text());
});
