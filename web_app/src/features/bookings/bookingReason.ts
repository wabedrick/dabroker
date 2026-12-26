export function requestReason(action: 'decline' | 'cancel', warning?: string | null): string | undefined {
  const recipient = action === 'decline' ? 'guest' : 'host';
  let value = '';
  while (true) {
    const input = window.prompt(
      (warning ? warning + ' ' : '') +
      (value ? 'Enter 1 to 500 characters. ' : '') +
      'Why do you want to ' + action + ' this booking? Your reason will be shared with the ' + recipient + '.',
      value,
    );
    if (input === null) return;
    value = input.trim();
    if (value.length && value.length <= 500) return value;
  }
}
