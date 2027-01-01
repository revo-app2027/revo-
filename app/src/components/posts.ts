import { useSyncExternalStore } from 'react';
import { Alert } from 'react-native';
import { supabase } from '../lib/supabase';

export type Post = {
  id: string;
  user_id: string;
  image_url: string;
  caption: string | null;
  profiles: { username: string | null; avatar_url: string | null } | null;
  likes: { user_id: string }[];
  comments: { count: number }[];
};

type State = { posts: Post[]; me: string; loading: boolean; composing: boolean; commenting: string };

let state: State = { posts: [], me: '', loading: false, composing: false, commenting: '' };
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
export const clearPosts = () => set({ posts: [], me: '', loading: false, composing: false, commenting: '' });
export const openComments = (id: string) => set({ commenting: id });
export const closeComments = () => set({ commenting: '' });

function update(id: string, change: (post: Post) => Post) {
  set({ posts: state.posts.map((p) => (p.id === id ? change(p) : p)) });
}

export const setCommentCount = (id: string, count: number) => update(id, (p) => ({ ...p, comments: [{ count }] }));

const busy = new Set<string>();

export async function toggleLike(post: Post) {
  const me = state.me;
  if (!me || busy.has(post.id)) return;
  busy.add(post.id);
  const liked = post.likes.some((l) => l.user_id === me);
  const apply = (on: boolean) => update(post.id, (p) => ({
    ...p,
    likes: [...p.likes.filter((l) => l.user_id !== me), ...(on ? [{ user_id: me }] : [])],
  }));
  apply(!liked); // يتغير فوراً قبل رد السيرفر
  try {
    const profile = await supabase.from('profiles').upsert({ id: me });
    if (profile.error) throw profile.error;
    const { error } = liked
      ? await supabase.from('likes').delete().eq('post_id', post.id).eq('user_id', me)
      : await supabase.from('likes').insert({ post_id: post.id });
    if (error) throw error;
  } catch (e: any) {
    apply(liked);
    Alert.alert('خطأ', e.message);
  } finally {
    busy.delete(post.id);
  }
}

export async function loadPosts() {
  set({ loading: true });
  const { data: auth } = await supabase.auth.getSession();
  const { data, error } = await supabase.from('posts')
    .select('id, user_id, image_url, caption, profiles!posts_user_id_fkey(username, avatar_url), likes(user_id), comments(count)')
    .order('created_at', { ascending: false }).limit(60);
  set({ loading: false, me: auth.session?.user.id ?? '', ...(data ? { posts: data as unknown as Post[] } : {}) });
  if (error) Alert.alert('خطأ', error.message);
}

export async function publish(base64: string, mimeType: string, caption: string) {
  const { data: auth } = await supabase.auth.getSession();
  const id = auth.session?.user.id;
  if (!id) throw new Error('سجل الدخول من جديد');

  // المنشور مربوط بالملف الشخصي، فلازم يكون موجود
  const profile = await supabase.from('profiles').upsert({ id });
  if (profile.error) throw profile.error;

  const path = `${id}/${Date.now()}.jpg`;
  const bytes = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
  const bucket = supabase.storage.from('posts');
  const upload = await bucket.upload(path, bytes, { contentType: mimeType });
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
