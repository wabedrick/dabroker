/** The server's answer when an administrator's password is right and a code was emailed to them. */
const LOGIN_CODE_REQUIRED = 'LOGIN_CODE_REQUIRED';

export function needsLoginCode(message: string): boolean {
  return message.includes(LOGIN_CODE_REQUIRED);
}

/** A request for a new code succeeds by being told, again, that a code is required. */
export async function requestLoginCode(signIn: () => Promise<unknown>, readError: (error: unknown) => string): Promise<void> {
  try {
    await signIn();
  } catch (error) {
    if (!needsLoginCode(readError(error))) throw error;
  }
}
