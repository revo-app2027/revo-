import { useSyncExternalStore } from 'react';

export type Tab = 'profile' | 'search' | 'messages' | 'reels' | 'index';

let current: Tab = 'index';
const listeners = new Set<() => void>();

export function go(tab: Tab) {
  current = tab;
  listeners.forEach((run) => run());
}

export function useTab() {
  return useSyncExternalStore(
    (run) => { listeners.add(run); return () => { listeners.delete(run); }; },
    () => current,
    () => current,
  );
}
