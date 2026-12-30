import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import test from 'node:test';
import { readApiOrigin } from '../src/lib/apiAddress.ts';

const root = new URL('../src', import.meta.url);
const files = readdirSync(root, { recursive: true, withFileTypes: true })
  .filter((entry) => entry.isFile() && /\.tsx?$/.test(entry.name))
  .map((entry) => [entry.name, readFileSync(join(entry.parentPath, entry.name), 'utf8')]);

test('no page adds a fee, quotes invented numbers or claims a company', () => {
  assert.ok(files.length > 50);
  for (const [name, text] of files) {
    assert.doesNotMatch(text, /service ?fee/i, name);
    assert.doesNotMatch(text, /\d+K\+|thousands of|24\/7 support/i, name);
    assert.doesNotMatch(text, /DaBroker (Ltd|Limited|Inc|LLC)/i, name);
  }
});

test('no address of ours is written into the code', () => {
  for (const [name, text] of files) assert.doesNotMatch(text, /duckdns|localhost|127\.0\.0\.1/, name);
});

test('the API uses the website address unless the build names a safe one', () => {
  assert.equal(readApiOrigin(undefined), '');
  assert.equal(readApiOrigin(' '), '');
  assert.equal(readApiOrigin('https://api.example.com/'), 'https://api.example.com');
  for (const wrong of ['http://api.example.com', 'api.example.com', 'https://api.example.com/api/v1', 'https://user@api.example.com']) {
    assert.throws(() => readApiOrigin(wrong), /VITE_API_ORIGIN/, wrong);
  }
});
