import * as ImagePicker from 'expo-image-picker';
import { useSyncExternalStore } from 'react';
import { Alert } from 'react-native';
import { supabase } from '../lib/supabase';
import { editImage } from './edit-store';

export type Story = {
  id: string;
  user_id: string;
  image_url: string;
  created_at: string;
  profiles: { username: string | null; name: string | null; avatar_url: string | null } | null;
  story_likes: { user_id: string }[];
};

type State = { me: string; myAvatar: string; stories: Story[]; viewing: string; uploading: boolean; seen: string[] };

const empty: State = { me: '', myAvatar: '', stories: [], viewing: '', uploading: false, seen: [] };
let state = empty;
const listeners = new Set<() => void>();

function set(change: Partial<State>) {
  state = { ...state, ...change };
  listeners.forEach((run) => run());
}

export function useStories() {
  return useSyncExternalStore(
    (run) => { listeners.add(run); return () => { listeners.delete(run); }; },
    () => state,
    () => state,
  );
}

export const clearStories = () => set(empty);
export const openStories = (userId: string) => set({ viewing: userId });
export const closeStories = () => set({ viewing: '' });
export const markSeen = (id: string) => { if (!state.seen.includes(id)) set({ seen: [...state.seen, id] }); };

const dayAgo = () => new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
const remove = async (story: { id: string; image_url: string }) => {
  const { error } = await supabase.from('stories').delete().eq('id', story.id);
  if (error) throw error;
  const path = story.image_url.split('/public/posts/')[1];
  if (path) await supabase.storage.from('posts').remove([path]);
};

export async function loadStories() {
  const { data: auth } = await supabase.auth.getSession();
  const me = auth.session?.user.id;
  if (!me) return;
  const [list, profile, old] = await Promise.all([
    supabase.from('stories')
      .select('id, user_id, image_url, created_at, profiles!stories_user_id_fkey(username, name, avatar_url), story_likes(user_id)')
      .gt('created_at', dayAgo()).order('created_at').limit(200),
    supabase.from('profiles').select('avatar_url').eq('id', me).maybeSingle(),
    supabase.from('stories').select('id, image_url').eq('user_id', me).lte('created_at', dayAgo()),
  ]);
  set({ me, myAvatar: profile.data?.avatar_url ?? '', ...(list.data ? { stories: list.data as unknown as Story[] } : {}) });
  // تنظيف قصصك المنتهية مع صورها
  for (const story of old.data ?? []) await remove(story).catch(() => {});
}

export async function addStory() {
  if (state.uploading) return;
  const result = await ImagePicker.launchImageLibraryAsync({ mediaTypes: ['images'], quality: 0.9, base64: true });
  if (result.canceled) return;
  const edited = await editImage(result.assets[0].base64!, true, state.myAvatar);
  if (!edited) return;
  set({ uploading: true });
  try {
    const { data: auth } = await supabase.auth.getSession();
    const id = auth.session!.user.id;
    const profile = await supabase.from('profiles').upsert({ id });
    if (profile.error) throw profile.error;
    const path = `${id}/story-${Date.now()}.jpg`;
    const bytes = Uint8Array.from(atob(edited.base64), (c) => c.charCodeAt(0));
    const bucket = supabase.storage.from('posts');
    const upload = await bucket.upload(path, bytes, { contentType: 'image/jpeg' });
    if (upload.error) throw upload.error;
    const { error } = await supabase.from('stories').insert({ image_url: bucket.getPublicUrl(path).data.publicUrl });
    if (error) {
      await bucket.remove([path]);
      throw error;
    }
    await loadStories();
  } catch (e: any) {
    Alert.alert('خطأ', e.message);
  }
  set({ uploading: false });
}

// قصة من غلاف الريل
export async function addCoverStory(bytes: Uint8Array) {
  const { data: auth } = await supabase.auth.getSession();
  const path = `${auth.session!.user.id}/story-${Date.now()}.jpg`;
  const bucket = supabase.storage.from('posts');
  const upload = await bucket.upload(path, bytes, { contentType: 'image/jpeg' });
  if (upload.error) throw upload.error;
  const { error } = await supabase.from('stories').insert({ image_url: bucket.getPublicUrl(path).data.publicUrl });
  if (error) {
    await bucket.remove([path]);
    throw error;
  }
  await loadStories();
}

export async function deleteStory(story: Story) {
  try {
    await remove(story);
    set({ stories: state.stories.filter((s) => s.id !== story.id) });
  } catch (e: any) {
    Alert.alert('خطأ', e.message);
  }
}

export async function toggleStoryLike(story: Story) {
  const me = state.me;
  const liked = story.story_likes.some((l) => l.user_id === me);
  const apply = (on: boolean) => set({
    stories: state.stories.map((s) => (s.id === story.id
      ? { ...s, story_likes: [...s.story_likes.filter((l) => l.user_id !== me), ...(on ? [{ user_id: me }] : [])] }
      : s)),
  });
  apply(!liked);
  const profile = await supabase.from('profiles').upsert({ id: me });
  const { error } = profile.error ? profile : liked
    ? await supabase.from('story_likes').delete().eq('story_id', story.id).eq('user_id', me)
    : await supabase.from('story_likes').insert({ story_id: story.id });
  if (error) {
    apply(liked);
    Alert.alert('خطأ', error.message);
  }
}
