import { useSyncExternalStore } from 'react';
import { Alert } from 'react-native';
import { supabase } from '../lib/supabase';
import { Edited } from './edit-store';

export type Post = {
  id: string;
  user_id: string;
  image_url: string;
  caption: string | null;
  profiles: { username: string | null; avatar_url: string | null } | null;
  likes: { user_id: string }[];
  comments: { count: number }[];
  saves: { user_id: string }[];
  reposts: { user_id: string }[];
};

type State = { posts: Post[]; me: string; loading: boolean; composing: boolean; commenting: string; following: string[]; followers: number; visiting: string };

let state: State = { posts: [], me: '', loading: false, composing: false, commenting: '', following: [], followers: 0, visiting: '' };
const listeners = new Set<() => void>();

function set(change: Partial<State>) {
  state = { ...state, ...change };
  listeners.forEach((run) => run());
}

export function usePosts() {
  return useSyncExternalStore(
    (run) => { listeners.add(run); return () => { listeners.delete(run); }; },
    () => state,
    () => state,
  );
}

export const openNewPost = () => set({ composing: true });
export const closeNewPost = () => set({ composing: false });
export const clearPosts = () => set({ posts: [], me: '', loading: false, composing: false, commenting: '', following: [], followers: 0, visiting: '' });
export const openComments = (id: string) => set({ commenting: id });
export const closeComments = () => set({ commenting: '' });
export const openUser = (id: string) => set({ visiting: id });
export const closeUser = () => set({ visiting: '' });

function update(id: string, change: (post: Post) => Post) {
  set({ posts: state.posts.map((p) => (p.id === id ? change(p) : p)) });
}

export const setCommentCount = (id: string, count: number) => update(id, (p) => ({ ...p, comments: [{ count }] }));

const busy = new Set<string>();

// لايك، حفظ، وإعادة نشر بيشتغلوا بنفس الطريقة
async function toggle(table: 'likes' | 'saves' | 'reposts', post: Post) {
  const me = state.me;
  const key = table + post.id;
  if (!me || busy.has(key)) return;
  busy.add(key);
  const on = post[table].some((row) => row.user_id === me);
  const apply = (value: boolean) => update(post.id, (p) => ({
    ...p,
    [table]: [...p[table].filter((row) => row.user_id !== me), ...(value ? [{ user_id: me }] : [])],
  }));
  apply(!on); // يتغير فوراً قبل رد السيرفر
  try {
    const profile = await supabase.from('profiles').upsert({ id: me });
    if (profile.error) throw profile.error;
    const { error } = on
      ? await supabase.from(table).delete().eq('post_id', post.id).eq('user_id', me)
      : await supabase.from(table).insert({ post_id: post.id });
    if (error && error.code !== '23505') throw error;
  } catch (e: any) {
    apply(on);
    Alert.alert('خطأ', e.message);
  } finally {
    busy.delete(key);
  }
}

export const toggleLike = (post: Post) => toggle('likes', post);
export const toggleSave = (post: Post) => toggle('saves', post);
export const toggleRepost = (post: Post) => toggle('reposts', post);

export async function loadFollows() {
  const { data: auth } = await supabase.auth.getSession();
  const me = auth.session?.user.id;
  if (!me) return;
  const [mine, fans] = await Promise.all([
    supabase.from('follows').select('following_id').eq('follower_id', me),
    supabase.from('follows').select('*', { count: 'exact', head: true }).eq('following_id', me),
  ]);
  if (mine.data) set({ following: mine.data.map((row) => row.following_id as string) });
  if (!fans.error) set({ followers: fans.count ?? 0 });
}

export async function toggleFollow(id: string) {
  const { data: auth } = await supabase.auth.getSession();
  const me = auth.session?.user.id;
  const key = 'follow' + id;
  if (!me || me === id || busy.has(key)) return;
  busy.add(key);
  const on = state.following.includes(id);
  const apply = (value: boolean) => set({ following: [...state.following.filter((x) => x !== id), ...(value ? [id] : [])] });
  apply(!on);
  try {
    const profile = await supabase.from('profiles').upsert({ id: me });
    if (profile.error) throw profile.error;
    const { error } = on
      ? await supabase.from('follows').delete().eq('follower_id', me).eq('following_id', id)
      : await supabase.from('follows').insert({ following_id: id });
    if (error && error.code !== '23505') throw error;
  } catch (e: any) {
    apply(on);
    Alert.alert('خطأ', e.message);
  } finally {
    busy.delete(key);
  }
}

export async function loadPosts() {
  set({ loading: true });
  loadFollows();
  const { data: auth } = await supabase.auth.getSession();
  const { data, error } = await supabase.from('posts')
    .select('id, user_id, image_url, caption, profiles!posts_user_id_fkey(username, avatar_url), likes(user_id), comments(count), saves(user_id), reposts(user_id)')
    .order('created_at', { ascending: false }).limit(100);
  set({ loading: false, me: auth.session?.user.id ?? '', ...(data ? { posts: data as unknown as Post[] } : {}) });
  if (error) Alert.alert('خطأ', error.message);
}

export async function publish({ base64, width, height }: Edited, caption: string) {
  const { data: auth } = await supabase.auth.getSession();
  const id = auth.session?.user.id;
  if (!id) throw new Error('سجل الدخول من جديد');

  // المنشور مربوط بالملف الشخصي، فلازم يكون موجود
  const profile = await supabase.from('profiles').upsert({ id });
  if (profile.error) throw profile.error;

  const path = `${id}/${Date.now()}_${width}x${height}.jpg`;
  const bytes = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
  const bucket = supabase.storage.from('posts');
  const upload = await bucket.upload(path, bytes, { contentType: 'image/jpeg' });
  if (upload.error) throw upload.error;

  const { error } = await supabase.from('posts').insert({
    image_url: bucket.getPublicUrl(path).data.publicUrl,
    caption: caption.trim() || null,
  });
  if (error) {
    await bucket.remove([path]);
    throw error;
  }
  await loadPosts();
}

async function remove(post: Post) {
  const { error } = await supabase.from('posts').delete().eq('id', post.id);
  if (error) return Alert.alert('خطأ', error.message);
  const path = post.image_url.split('/public/posts/')[1];
  if (path) await supabase.storage.from('posts').remove([path]);
  set({ posts: state.posts.filter((p) => p.id !== post.id) });
}

export const confirmRemove = (post: Post) => Alert.alert('حذف المنشور', 'متأكد بدك تحذف هالمنشور؟', [
  { text: 'إلغاء', style: 'cancel' },
  { text: 'حذف', style: 'destructive', onPress: () => { remove(post); } },
]);
