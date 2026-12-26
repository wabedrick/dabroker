import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
const pages = read('nginx.conf').split('location / {')[1];
const header = (name) => pages.match(new RegExp(`add_header ${name} "([^"]+)" always;`))?.[1];
const policy = Object.fromEntries((header('Content-Security-Policy') ?? '').split('; ').map((rule) => {
  const [name, ...sources] = rule.split(' ');
  return [name, sources];
}));

test('other sites cannot frame our pages', () => {
  assert.deepEqual(policy['frame-ancestors'], ["'none'"]);
  assert.equal(header('X-Frame-Options'), 'DENY');
});

test('only our own scripts run', () => {
  for (const rule of ['default-src', 'script-src', 'base-uri']) assert.deepEqual(policy[rule], ["'self'"]);
  assert.deepEqual(policy['object-src'], ["'none'"]);
});

test('the policy still allows what the pages load', () => {
  assert.match(read('src/styles/globals.css'), /fonts\.googleapis\.com/);
  assert.ok(policy['style-src'].includes('https://fonts.googleapis.com'));
  assert.ok(policy['font-src'].includes('https://fonts.gstatic.com'));
  for (const source of ['data:', 'blob:', 'https:']) assert.ok(policy['img-src'].includes(source));
});

test('the remaining protective headers are sent', () => {
  assert.equal(header('X-Content-Type-Options'), 'nosniff');
  assert.ok(header('Referrer-Policy'));
  assert.ok(header('Permissions-Policy'));
});
