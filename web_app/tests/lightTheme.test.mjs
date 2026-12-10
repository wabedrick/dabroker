import test from 'node:test';
import assert from 'node:assert/strict';

const values = new Map();
const attributes = new Map();
globalThis.localStorage = {
  getItem: (key) => values.get(key) ?? null,
  setItem: (key, value) => values.set(key, value),
  removeItem: (key) => values.delete(key),
};
globalThis.document = { documentElement: { setAttribute: (key, value) => attributes.set(key, value), style: {} } };
const { useThemeStore } = await import('../src/store/themeStore.ts');

test('light default can toggle to dark, persist it and restore it', async () => {
  assert.equal(useThemeStore.getState().theme, 'light');
  useThemeStore.getState().toggleTheme();
  assert.equal(useThemeStore.getState().theme, 'dark');
  assert.equal(attributes.get('data-theme'), 'dark');
  assert.equal(document.documentElement.style.colorScheme, 'dark');
  const saved = values.get('dabroker-theme');
  assert.equal(JSON.parse(saved).state.theme, 'dark');
  useThemeStore.getState().setTheme('light');
  values.set('dabroker-theme', saved);
  await useThemeStore.persist.rehydrate();
  assert.equal(useThemeStore.getState().theme, 'dark');
});

test('invalid saved appearance falls back to light without replacing actions', async () => {
  values.set('dabroker-theme', JSON.stringify({ state: { theme: 'invalid', toggleTheme: 3 }, version: 0 }));
  await useThemeStore.persist.rehydrate();
  assert.equal(useThemeStore.getState().theme, 'light');
  assert.equal(typeof useThemeStore.getState().toggleTheme, 'function');
});
