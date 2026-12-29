/** Asks the person to agree to the terms, wherever they are on the site. */
type Ask = () => Promise<boolean>;

let ask: Ask | null = null;
let open: Promise<boolean> | null = null;

/** The dialog registers itself here; the returned function removes it. */
export function setPolicyPrompt(handler: Ask): () => void {
  ask = handler;
  return () => {
    if (ask === handler) ask = null;
  };
}

/** Requests refused together share one question. */
export function requestAgreement(): Promise<boolean> {
  if (!ask) return Promise.resolve(false);
  open ??= ask().finally(() => { open = null; });
  return open;
}

interface RefusedRequest { response?: { status?: number }; config?: { agreedToPolicies?: boolean } }

/**
 * Sends a refused post once more after the person agrees. Returns null when
 * the refusal stands: a different error, a second refusal, or no agreement.
 */
export async function retryAfterAgreement<E extends RefusedRequest, T>(
  error: E, send: (config: NonNullable<E['config']>) => Promise<T>,
): Promise<{ response: T } | null> {
  const { config } = error;
  if (error.response?.status !== 428 || !config || config.agreedToPolicies) return null;
  if (!(await requestAgreement())) return null;
  config.agreedToPolicies = true;
  return { response: await send(config) };
}
