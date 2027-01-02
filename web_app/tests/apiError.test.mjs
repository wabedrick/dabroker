import assert from 'node:assert/strict';
import test from 'node:test';
import { extractApiError } from '../src/lib/utils.ts';

test('server messages are shown as they are', () => {
  assert.equal(extractApiError({ response: { data: { message: 'Those dates are taken.' } } }), 'Those dates are taken.');
  assert.equal(extractApiError({ response: { data: { errors: { price: ['Enter a price'] } } } }), 'Enter a price');
});

test('failures without a message are explained in plain words', () => {
  const failed = Object.assign(new Error('Request failed with status code 502'), { isAxiosError: true });
  assert.match(extractApiError(Object.assign(failed, { response: { data: '<html>' } })), /try again in a moment/);
  assert.match(extractApiError(Object.assign(new Error('Network Error'), { isAxiosError: true, response: undefined })), /internet connection/);
  assert.equal(extractApiError(new Error('Enter an amount')), 'Enter an amount');
});
