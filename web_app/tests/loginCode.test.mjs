import assert from 'node:assert/strict';
import test from 'node:test';
import { needsLoginCode, requestLoginCode } from '../src/lib/loginCode.ts';

const readError = (error) => error.message;

test('only the code-required answer opens the second sign-in step', () => {
  assert.equal(needsLoginCode('LOGIN_CODE_REQUIRED'), true);
  assert.equal(needsLoginCode('OTP_VERIFICATION_REQUIRED'), false);
  assert.equal(needsLoginCode('These credentials do not match our records.'), false);
});

test('asking for a new code succeeds when the server asks for it again', async () => {
  await requestLoginCode(() => Promise.reject(new Error('LOGIN_CODE_REQUIRED')), readError);
});

test('asking for a new code reports a real failure', async () => {
  await assert.rejects(
    requestLoginCode(() => Promise.reject(new Error('Too many verification code requests.')), readError),
    /Too many/,
  );
});
