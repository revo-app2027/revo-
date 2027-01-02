import { File } from 'expo-file-system';
import { ImageManipulator, SaveFormat } from 'expo-image-manipulator';
import * as ImagePicker from 'expo-image-picker';
import { VideoThumbnail } from 'expo-video';
import { useSyncExternalStore } from 'react';
import { Alert } from 'react-native';
import { supabase } from '../lib/supabase';
import { Overlay } from './overlays';

export type Reel = {
  id: string;
  user_id: string;
  video_url: string;
  cover_url: string | null;
  caption: string | null;
  duration: number;
  trim_start: number;
  trim_end: number;
  speed: number;
  muted: boolean;
  profiles: { username: string | null; avatar_url: string | null } | null;
  overlays: Overlay[];
  reel_likes: { user_id: string }[];
  reel_saves: { user_id: string }[];
  reel_reposts: { user_id: string }[];
  reel_comments: { count: number }[];
};
export type Draft = { uri: string; duration: number; mime: string };
export type Edit = { start: number; end: number; speed: number; muted: boolean; overlays: Overlay[] };

type State = { reels: Reel[]; me: string; loading: boolean; draft: Draft | null; focus: string };
const empty: State = { reels: [], me: '', loading: false, draft: null, focus: '' };

let state = empty;
const listeners = new Set<() => void>();

function set(change: Partial<State>) {
  state = { ...state, ...change };
  listeners.forEach((run) => run());
}

export function useReels() {
  return useSyncExternalStore(
    (run) => { listeners.add(run); return () => { listeners.delete(run); }; },
    () => state,
    () => state,
  );
}

export const clearReels = () => set(empty);
export const closeDraft = () => set({ draft: null });
export const focusReel = (id: string) => set({ focus: id });

const MAX_BYTES = 50 * 1024 * 1024; // حد الملف بخطة Supabase المجانية
const MAX_SECONDS = 180;

export async function pickVideo() {
  try {
    const result = await ImagePicker.launchImageLibraryAsync({ mediaTypes: ['videos'] });
    if (result.canceled) return;
    const asset = result.assets[0];
    const size = asset.fileSize ?? new File(asset.uri).size ?? 0;
    const duration = (asset.duration ?? 0) / 1000;
    if (size > MAX_BYTES) return Alert.alert('الفيديو كبير', 'الحد الأقصى 50 ميغا. جرّب فيديو أقصر.');
    if (duration > MAX_SECONDS) return Alert.alert('الفيديو طويل', 'الحد الأقصى 3 دقايق.');
    if (duration && duration < 1) return Alert.alert('الفيديو قصير', 'لازم يكون ثانية على الأقل.');
    set({ draft: { uri: asset.uri, duration, mime: asset.mimeType ?? 'video/mp4' } });
  } catch (e: any) {
    Alert.alert('خطأ', e.message);
  }
}

export async function loadReels() {
  set({ loading: true });
  const { data: auth } = await supabase.auth.getSession();
  const { data, error } = await supabase.from('reels')
    .select('id, user_id, video_url, cover_url, caption, duration, trim_start, trim_end, speed, muted, overlays, profiles!reels_user_id_fkey(username, avatar_url), reel_likes(user_id), reel_saves(user_id), reel_reposts(user_id), reel_comments(count)')
    .order('created_at', { ascending: false }).limit(50);
  set({ loading: false, me: auth.session?.user.id ?? '', ...(data ? { reels: data as unknown as Reel[] } : {}) });
  if (error) Alert.alert('خطأ', error.message);
}

// صورة الغلاف من أول لقطة بعد القص
async function coverBytes(frame: VideoThumbnail) {
  const image = await ImageManipulator.manipulate(frame).renderAsync();
  const saved = await image.saveAsync({ format: SaveFormat.JPEG, compress: 0.8 });
  return new File(saved.uri).bytes();
}

export async function publishReel(draft: Draft, edit: Edit, duration: number, caption: string, frame: VideoThumbnail | null) {
  const { data: auth } = await supabase.auth.getSession();
  const id = auth.session?.user.id;
  if (!id) throw new Error('سجل الدخول من جديد');
  const profile = await supabase.from('profiles').upsert({ id });
  if (profile.error) throw profile.error;

  const bucket = supabase.storage.from('reels');
  const name = `${id}/${Date.now()}`;
  const path = `${name}.${draft.mime === 'video/quicktime' ? 'mov' : draft.mime === 'video/webm' ? 'webm' : 'mp4'}`;
  const upload = await bucket.upload(path, await new File(draft.uri).bytes(), { contentType: draft.mime });
  if (upload.error) throw upload.error;

  const uploaded = [path];
  let cover: string | null = null;
  try {
    if (frame) {
      const result = await bucket.upload(`${name}.jpg`, await coverBytes(frame), { contentType: 'image/jpeg' });
      if (!result.error) { uploaded.push(`${name}.jpg`); cover = bucket.getPublicUrl(`${name}.jpg`).data.publicUrl; }
    }
  } catch {
    // الغلاف اختياري، الريل بينتشر بدونه
  }

  const { error } = await supabase.from('reels').insert({
    video_url: bucket.getPublicUrl(path).data.publicUrl,
    cover_url: cover,
    caption: caption.trim() || null,
    duration, trim_start: edit.start, trim_end: edit.end, speed: edit.speed, muted: edit.muted, overlays: edit.overlays,
  });
  if (error) {
    await bucket.remove(uploaded);
    throw error;
  }
  await loadReels();
}

export const setReelComments = (id: string, count: number) =>
  set({ reels: state.reels.map((r) => (r.id === id ? { ...r, reel_comments: [{ count }] } : r)) });

const busy = new Set<string>();

// لايك، حفظ، وإعادة نشر بيشتغلوا بنفس الطريقة
async function toggle(table: 'reel_likes' | 'reel_saves' | 'reel_reposts', reel: Reel) {
  const me = state.me;
  const key = table + reel.id;
  if (!me || busy.has(key)) return;
  busy.add(key);
  const on = reel[table].some((row) => row.user_id === me);
  const apply = (value: boolean) => set({
    reels: state.reels.map((r) => (r.id === reel.id
      ? { ...r, [table]: [...r[table].filter((row) => row.user_id !== me), ...(value ? [{ user_id: me }] : [])] }
      : r)),
  });
  apply(!on);
  try {
    const profile = await supabase.from('profiles').upsert({ id: me });
    if (profile.error) throw profile.error;
    const { error } = on
      ? await supabase.from(table).delete().eq('reel_id', reel.id).eq('user_id', me)
      : await supabase.from(table).insert({ reel_id: reel.id });
    if (error && error.code !== '23505') throw error;
  } catch (e: any) {
    apply(on);
    Alert.alert('خطأ', e.message);
  } finally {
    busy.delete(key);
  }
}

export const toggleReelLike = (reel: Reel) => toggle('reel_likes', reel);
export const toggleReelSave = (reel: Reel) => toggle('reel_saves', reel);
export const toggleReelRepost = (reel: Reel) => toggle('reel_reposts', reel);

async function remove(reel: Reel) {
  const { error } = await supabase.from('reels').delete().eq('id', reel.id);
  if (error) return Alert.alert('خطأ', error.message);
  const paths = [reel.video_url, reel.cover_url].map((url) => url?.split('/public/reels/')[1]).filter(Boolean) as string[];
  await supabase.storage.from('reels').remove(paths);
  set({ reels: state.reels.filter((r) => r.id !== reel.id) });
}

export const confirmRemoveReel = (reel: Reel) => Alert.alert('حذف الريل', 'متأكد بدك تحذف هالفيديو؟', [
  { text: 'إلغاء', style: 'cancel' },
  { text: 'حذف', style: 'destructive', onPress: () => { remove(reel); } },
]);
