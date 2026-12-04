import assert from 'node:assert/strict';
import test from 'node:test';
import { saveLodging } from '../src/features/lodgings/saveLodging.ts';

test('retries partial saves using the same listing and confirmed photos and rooms', async () => {
  const progress = { uploaded: new Set(), roomIds: new Map(), removed: new Set() };
  const files = [{ name: 'one.jpg' }, { name: 'two.jpg' }];
  const rooms = [{ name: 'Double', capacity: '2', price: '50000' }, { name: 'Single', capacity: '1', price: '30000' }];
  const uploads = [], creates = [], updates = [], saves = [];
  let fail = true;
  const api = {
    save: async (id, data) => { saves.push(id); assert.equal(data.title, 'Owner lodge'); return 'listing-uuid'; },
    upload: async (id, file) => { assert.equal(id, 'listing-uuid'); uploads.push(file.name); },
    room: async (id, roomId, data) => {
      assert.equal(data.currency, 'UGX');
      assert.equal(typeof data.price, 'string');
      if (data.name === 'Single' && fail) { fail = false; throw new Error('offline'); }
      if (roomId) updates.push(roomId); else creates.push(data.name);
      return roomId ?? data.name;
    },
    removeRoom: async () => {},
  };
  const data = { title: 'Owner lodge', currency: 'UGX' };
  await assert.rejects(saveLodging(api, progress, data, files, rooms, []), /offline/);
  await saveLodging(api, progress, data, files, rooms, []);
  assert.deepEqual(saves, [undefined, 'listing-uuid']);
  assert.deepEqual(uploads, ['one.jpg', 'two.jpg']);
  assert.deepEqual(creates, ['Double', 'Single']);
  assert.deepEqual(updates, ['Double']);
});
