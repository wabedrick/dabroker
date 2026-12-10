import { create } from 'zustand';

// Ignore legacy saved dark preferences; the product uses light appearance.
export const useThemeStore = create<{ theme: 'light' }>(() => ({ theme: 'light' }));
