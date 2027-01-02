import { useSyncExternalStore } from 'react';

export type Edited = { base64: string; width: number; height: number };
export type Shape = 'story' | 'original' | '1:1' | '4:5' | '16:9' | '9:16';
type Request = { base64: string; story: boolean; avatar: string; done: (result: Edited | null) => void };

let request: Request | null = null;
const listeners = new Set<() => void>();
const set = (next: Request | null) => { request = next; listeners.forEach((run) => run()); };

export function useEditRequest() {
  return useSyncExternalStore(
    (run) => { listeners.add(run); return () => { listeners.delete(run); }; },
    () => request,
    () => request,
  );
}

// بتفتح صفحة التعديل وبترجع الصورة الجاهزة، أو null إذا لغيت
export const editImage = (base64: string, story: boolean, avatar = '') =>
  new Promise<Edited | null>((resolve) => {
    set({ base64, story, avatar, done: (result) => { set(null); resolve(result); } });
  });
