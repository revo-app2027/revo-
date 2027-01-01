import { useSyncExternalStore } from 'react';
import { Alert } from 'react-native';
import { supabase } from '../lib/supabase';

export type Message = { id: string; sender_id: string; receiver_id: string; body: string; created_at: string; read_at: string | null };
export type Person = { id: string; username: string | null; name: string | null; avatar_url: string | null };

type State = { me: string; messages: Message[]; people: Record<string, Person>; open: string; loading: boolean };

const empty: State = { me: '', messages: [], people: {}, open: '', loading: false };
let state = empty;
const listeners = new Set<() => void>();

function set(change: Partial<State>) {
  state = { ...state, ...change };
  listeners.forEach((run) => run());
}

export function useChats() {
  return useSyncExternalStore(
    (run) => { listeners.add(run); return () => { listeners.delete(run); }; },
    () => state,
    () => state,
  );
}

export const clearChats = () => set(empty);
export const closeChat = () => set({ open: '' });
export const openChat = (id: string) => {
  set({ open: id });
  loadPeople([id]);
};

export async function loadPeople(ids: string[]) {
  const missing = ids.filter((id) => !state.people[id]);
  if (!missing.length) return;
  const { data } = await supabase.from('profiles').select('id, username, name, avatar_url').in('id', missing);
  if (data) set({ people: { ...state.people, ...Object.fromEntries((data as Person[]).map((p) => [p.id, p])) } });
}

// الرسائل مرتبة من الأحدث للأقدم. قواعد قاعدة البيانات بترجع رسائلك بس
export async function loadMessages(showError = false) {
  const { data: auth } = await supabase.auth.getSession();
  const me = auth.session?.user.id;
  if (!me) return;
  set({ me, loading: true });
  const { data, error } = await supabase.from('messages').select().order('created_at', { ascending: false }).limit(500);
  set({ loading: false, ...(data ? { messages: data as Message[] } : {}) });
  if (error) {
    if (showError) Alert.alert('خطأ', error.message);
    return;
  }
  await loadPeople([...new Set((data as Message[]).map((m) => (m.sender_id === me ? m.receiver_id : m.sender_id)))]);
}

// الرسائل الجديدة بتوصل فوراً
export function watchMessages() {
  loadMessages();
  const channel = supabase.channel('messages')
    .on('postgres_changes', { event: '*', schema: 'public', table: 'messages' }, () => { loadMessages(); })
    .subscribe();
  // احتياط إذا انقطع الاتصال الفوري
  const timer = setInterval(() => { loadMessages(); }, 15000);
  return () => { clearInterval(timer); supabase.removeChannel(channel); };
}

export async function sendMessage(to: string, body: string) {
  const profile = await supabase.from('profiles').upsert({ id: state.me });
  if (profile.error) throw profile.error;
  const { data, error } = await supabase.from('messages').insert({ receiver_id: to, body }).select().single();
  if (error) throw error;
  set({ messages: [data as Message, ...state.messages.filter((m) => m.id !== data.id)] });
}

export async function markRead(from: string) {
  const unread = (m: Message) => m.sender_id === from && m.receiver_id === state.me && !m.read_at;
  if (!state.messages.some(unread)) return;
  const now = new Date().toISOString();
  set({ messages: state.messages.map((m) => (unread(m) ? { ...m, read_at: now } : m)) });
  await supabase.from('messages').update({ read_at: now }).eq('sender_id', from).eq('receiver_id', state.me).is('read_at', null);
}

export async function deleteMessage(id: string) {
  const { error } = await supabase.from('messages').delete().eq('id', id);
  if (error) return Alert.alert('خطأ', error.message);
  set({ messages: state.messages.filter((m) => m.id !== id) });
}

const pad = (n: number) => String(n).padStart(2, '0');
export const clock = (iso: string) => { const d = new Date(iso); return `${d.getHours()}:${pad(d.getMinutes())}`; };

export function day(iso: string) {
  const d = new Date(iso);
  const yesterday = new Date();
  yesterday.setDate(yesterday.getDate() - 1);
  if (d.toDateString() === new Date().toDateString()) return 'اليوم';
  if (d.toDateString() === yesterday.toDateString()) return 'أمس';
  return `${d.getDate()}/${d.getMonth() + 1}/${d.getFullYear()}`;
}
