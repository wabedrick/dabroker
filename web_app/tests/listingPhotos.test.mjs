import assert from 'node:assert/strict';
import test from 'node:test';
import { photoProblem, savePhotos } from '../src/lib/listingPhotos.ts';

const recorder = (failOnce) => {
  const calls = [];
  let fail = failOnce;
  return { calls, api: {
    remove: async (id) => { calls.push(`remove ${id}`); },
    upload: async (file, key) => {
      if (fail === file.name) { fail = undefined; throw new Error('offline'); }
      calls.push(`upload ${file.name} ${key}`);
      return `saved-${key}`;
    },
    order: async (ids) => { calls.push(`order ${ids.join(',')}`); },
  } };
};

test('a new listing uploads its photos in order and does not need a separate order', async () => {
  const { api, calls } = recorder();
  await savePhotos(api, [], [{ key: 'k1', file: { name: 'a' } }, { key: 'k2', file: { name: 'b' } }], new Map());
  assert.deepEqual(calls, ['upload a k1', 'upload b k2']);
});

test('removed photos are deleted and a new cover is saved', async () => {
  const { api, calls } = recorder();
  await savePhotos(api, ['old1', 'old2'], [{ key: 'k1', file: { name: 'a' } }, { key: 'old2' }], new Map());
  assert.deepEqual(calls, ['remove old1', 'upload a k1', 'order saved-k1,old2']);
});

test('nothing is sent when nothing changed', async () => {
  const { api, calls } = recorder();
  await savePhotos(api, ['old1', 'old2'], [{ key: 'old1' }, { key: 'old2' }], new Map());
  assert.deepEqual(calls, []);
});

test('a retry does not upload finished photos again', async () => {
  const { api, calls } = recorder('b');
  const sent = new Map();
  const photos = [{ key: 'k1', file: { name: 'a' } }, { key: 'k2', file: { name: 'b' } }];
  await assert.rejects(savePhotos(api, [], photos, sent), /offline/);
  await savePhotos(api, [], photos, sent);
  assert.deepEqual(calls, ['upload a k1', 'upload b k2']);
});

test('only photo files the server accepts are taken', () => {
  assert.equal(photoProblem([{ type: 'image/png', size: 10 }]), null);
  assert.match(photoProblem([{ type: 'image/heic', size: 10 }]), /JPG/);
  assert.match(photoProblem([{ type: 'image/png', size: 11 * 1024 * 1024 }]), /10 MB/);
});
