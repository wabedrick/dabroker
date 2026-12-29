import assert from 'node:assert/strict';
import test from 'node:test';
import { requestAgreement, retryAfterAgreement, setPolicyPrompt } from '../src/lib/policyPrompt.ts';

const refused = () => ({ response: { status: 428 }, config: {} });

test('a refused post is sent once more after agreeing', async (t) => {
  t.after(setPolicyPrompt(async () => true));
  let sent = 0;
  const error = refused();
  const result = await retryAfterAgreement(error, async () => { sent += 1; return 'ok'; });
  assert.deepEqual(result, { response: 'ok' });
  assert.equal(sent, 1);
  // The same request refused again is reported, not asked about forever.
  assert.equal(await retryAfterAgreement(error, async () => assert.fail()), null);
});

test('declining, other errors and pages without the dialog send nothing', async () => {
  const never = async () => assert.fail('must not send');
  assert.equal(await retryAfterAgreement(refused(), never), null);
  const remove = setPolicyPrompt(async () => false);
  assert.equal(await retryAfterAgreement(refused(), never), null);
  assert.equal(await retryAfterAgreement({ response: { status: 422 }, config: {} }, never), null);
  assert.equal(await retryAfterAgreement({ config: {} }, never), null);
  remove();
});

test('requests refused together share one question', async (t) => {
  let asked = 0;
  t.after(setPolicyPrompt(async () => { asked += 1; return true; }));
  assert.deepEqual(await Promise.all([requestAgreement(), requestAgreement()]), [true, true]);
  assert.equal(asked, 1);
  await requestAgreement();
  assert.equal(asked, 2);
});
