import assert from 'node:assert/strict';
import test from 'node:test';
import { formatMinor } from '../src/lib/minorMoney.ts';

test('staff see exact amounts for currencies with and without decimals', () => {
  assert.equal(formatMinor(97100, 'UGX', 0), 'UGX 97,100');
  assert.equal(formatMinor(1234567, 'UGX', 0), 'UGX 1,234,567');
  assert.equal(formatMinor(5, 'KES', 2), 'KES 0.05');
  assert.equal(formatMinor(123456, 'KES', 2), 'KES 1,234.56');
  assert.equal(formatMinor(0, 'UGX', 0), 'UGX 0');
});
