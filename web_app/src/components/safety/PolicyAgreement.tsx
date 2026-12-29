import React from 'react';
import { safetyApi } from '@/api/safety';
import { setPolicyPrompt } from '@/lib/policyPrompt';
import { extractApiError } from '@/lib/utils';
import Dialog from './Dialog';
import PolicyLinks from './PolicyLinks';

/** Shown when the server refuses a post until the terms are accepted. */
export default function PolicyAgreement() {
  const [answer, setAnswer] = React.useState<((agreed: boolean) => void) | null>(null);
  const [busy, setBusy] = React.useState(false);
  const [error, setError] = React.useState('');

  React.useEffect(() => setPolicyPrompt(() => new Promise((resolve) => {
    setError('');
    setAnswer(() => resolve);
  })), []);

  if (!answer) return null;

  function finish(agreed: boolean) {
    answer?.(agreed);
    setAnswer(null);
  }
  async function agree() {
    setBusy(true);
    setError('');
    try {
      await safetyApi.acceptPolicies();
      finish(true);
    } catch (failure) {
      setError(extractApiError(failure));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog title="Before you post" busy={busy} onClose={() => finish(false)}>
      <p>Everyone who lists, messages or reviews on DaBroker agrees to the same rules. Fraud, misleading listings, harassment, hate, sexual or violent content and spam are not allowed. We remove them and may close the account.</p>
      <p style={{ display: 'flex', flexWrap: 'wrap', gap: 16, marginTop: 12 }}><PolicyLinks /></p>
      {error && <p role="alert" className="form-error">{error}</p>}
      <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 12, marginTop: 16 }}>
        <button type="button" className="btn btn-ghost" disabled={busy} onClick={() => finish(false)}>Not now</button>
        <button type="button" className="btn btn-primary" disabled={busy} onClick={() => void agree()}>{busy ? 'Saving…' : 'I agree'}</button>
      </div>
    </Dialog>
  );
}
