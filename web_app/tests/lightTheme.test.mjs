import test from 'node:test';
import assert from 'node:assert/strict';

test('web theme ignores a previously persisted dark choice', async () => {
  globalThis.localStorage = { getItem: () => JSON.stringify({ state: { theme: 'dark' }, version: 0 }) };
  const { useThemeStore } = await import('../src/store/themeStore.ts');
  assert.equal(useThemeStore.getState().theme, 'light');
  delete globalThis.localStorage;
});
