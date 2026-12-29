import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { canSendReport, moderationDecisions, otherPerson, reportLabels, reportReasons } from '../src/lib/reporting.ts';

const server = (path) => readFileSync(new URL(`../../backend/api/app/${path}`, import.meta.url), 'utf8');

test('a report needs a reason, and words when no category fits', () => {
  assert.equal(canSendReport('', 'Something'), false);
  assert.equal(canSendReport('spam', ''), true);
  assert.equal(canSendReport('other', '  '), false);
  assert.equal(canSendReport('other', 'Not their house'), true);
});

test('either side of a conversation finds the other person', () => {
  const guest = { id: 1, name: 'Guest' };
  const host = { id: 2, name: 'Host' };
  assert.equal(otherPerson([guest, host], 1), host);
  assert.equal(otherPerson([guest, host], 2), guest);
  assert.equal(otherPerson([undefined, { id: 0, name: '' }], 1), undefined);
});

test('the server knows every type, reason and action offered here', () => {
  const model = server('Models/ContentReport.php');
  for (const name of [...Object.keys(reportLabels), ...Object.keys(reportReasons)]) assert.match(model, new RegExp(`'${name}'`));
  const review = server('Actions/Safety/ReviewContentReportAction.php');
  for (const { action } of Object.values(moderationDecisions)) assert.match(review, new RegExp(`'${action}'`));
});
