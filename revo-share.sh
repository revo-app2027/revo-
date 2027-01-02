#!/bin/bash
set -e
test -f app/src/components/timeline.tsx || { echo "❌ شغّل الأمر من مجلد revo-"; exit 1; }
echo "⏳ عم نزل أدوات الصوت..."
(cd app && npm install expo-audio@~58.0.12 expo-document-picker@~58.0.5)
cat > 'app/src/app/reels.tsx' <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { useEventListener } from 'expo';
import { Image } from 'expo-image';
import { useVideoPlayer, VideoView } from 'expo-video';
import { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, FlatList, Pressable, Share, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import Overlays from '../components/overlays';
import PersonAvatar from '../components/person-avatar';
import Soundtrack from '../components/soundtrack';
import { openComments, openUser, usePosts } from '../components/posts';
import { confirmRemoveReel, focusReel, loadReels, newReel, Reel, toggleReelLike, toggleReelRepost, toggleReelSave, useReels } from '../components/reels-store';
import { useTab } from '../components/tabs-state';

// الفيديو الظاهر بس هو اللي بيشتغل
function Player({ reel, width, height }: { reel: Reel; width: number; height: number }) {
  const [time, setTime] = useState(reel.trim_start);
  const [paused, setPaused] = useState(false);
  const [ready, setReady] = useState(false);
  const player = useVideoPlayer(reel.video_url, (p) => {
    p.timeUpdateEventInterval = 0.05;
    p.muted = reel.muted;
    p.playbackRate = reel.speed;
    p.currentTime = reel.trim_start;
    p.play();
  });
  const restart = () => { player.currentTime = reel.trim_start; player.play(); };
  useEventListener(player, 'timeUpdate', ({ currentTime }) => {
    if (reel.overlays?.length || reel.audio?.length) setTime(currentTime);
    if (currentTime >= reel.trim_end - 0.03) restart();
  });
  useEventListener(player, 'playToEnd', restart);

  function toggle() {
    if (paused) player.play();
    else player.pause();
    setPaused(!paused);
  }

  return (
    <Pressable style={StyleSheet.absoluteFill} onPress={toggle}>
      <VideoView player={player} style={StyleSheet.absoluteFill} contentFit="contain" nativeControls={false}
        surfaceType="textureView" onFirstFrameRender={() => setReady(true)} />
      <Soundtrack clips={reel.audio} time={time} playing={ready && !paused} speed={reel.speed} />
      <Overlays items={reel.overlays} time={time} width={width} height={height} />
      {!ready && <ActivityIndicator style={s.middle} size="large" color="#4FA3FF" />}
      {paused && <Ionicons style={s.middle} name="play" size={72} color="rgba(255,255,255,0.8)" />}
    </Pressable>
  );
}

export default function Reels() {
  const tab = useTab();
  const insets = useSafeAreaInsets();
  const { reels, me, loading, draft, focus } = useReels();
  const { visiting } = usePosts();
  const [height, setHeight] = useState(0);
  const [width, setWidth] = useState(0);
  const [index, setIndex] = useState(0);
  const list = useRef<FlatList<Reel>>(null);
  // نفس نسبة شاشة المحرر، حتى يضل النص بمحله
  const stageWidth = Math.min(width, (height * 9) / 16);
  const stageHeight = (stageWidth * 16) / 9;
  const visible = tab === 'reels' && !draft && !visiting;

  useEffect(() => { if (tab === 'reels') loadReels(); }, [tab]);

  // لما تفتح ريل من الملف الشخصي
  useEffect(() => {
    const target = reels.findIndex((r) => r.id === focus);
    if (!focus || target < 0 || !height) return;
    list.current?.scrollToOffset({ offset: target * height, animated: false });
    setIndex(target);
    focusReel('');
  }, [focus, reels, height]);

  return (
    <View style={s.screen} onLayout={(e) => { const h = e.nativeEvent.layout.height; if (h) { setHeight(h); setWidth(e.nativeEvent.layout.width); } }}>
      {height > 0 && (
        <FlatList
          ref={list}
          data={reels}
          keyExtractor={(r) => r.id}
          pagingEnabled
          showsVerticalScrollIndicator={false}
          windowSize={3}
          getItemLayout={(_, i) => ({ length: height, offset: height * i, index: i })}
          onScroll={(e) => setIndex(Math.round(e.nativeEvent.contentOffset.y / height))}
          scrollEventThrottle={32}
          refreshing={loading}
          onRefresh={loadReels}
          ListEmptyComponent={
            <View style={[s.empty, { height }]}>
              {loading
                ? <ActivityIndicator size="large" color="#4FA3FF" />
                : <Pressable style={s.emptyBox} onPress={newReel}>
                    <Ionicons name="videocam-outline" size={56} color="#6BA4FF" />
                    <Text style={s.emptyTitle}>لا توجد ريلز بعد</Text>
                    <Text style={s.muted}>اضغط لتنشر أول فيديو</Text>
                  </Pressable>}
            </View>
          }
          renderItem={({ item, index: i }) => {
            const liked = item.reel_likes.some((row) => row.user_id === me);
            return (
              <View style={{ height, backgroundColor: '#000000' }}>
                <View style={[s.stage, { width: stageWidth, height: stageHeight, top: (height - stageHeight) / 2, left: (width - stageWidth) / 2 }]}>
                  {item.cover_url && <Image source={{ uri: item.cover_url }} style={StyleSheet.absoluteFill} contentFit="contain" />}
                  {visible && i === index && <Player reel={item} width={stageWidth} height={stageHeight} />}
                </View>

                <View style={s.side}>
                  <Pressable style={s.action} onPress={() => toggleReelLike(item)} accessibilityLabel="like">
                    <Ionicons name={liked ? 'heart' : 'heart-outline'} size={34} color={liked ? '#FF3B6B' : '#FFFFFF'} />
                    <Text style={s.count}>{item.reel_likes.length}</Text>
                  </Pressable>
                  <Pressable style={s.action} onPress={() => openComments('reel:' + item.id)} accessibilityLabel="comments">
                    <Ionicons name="chatbubble-outline" size={31} color="#FFFFFF" />
                    <Text style={s.count}>{item.reel_comments[0]?.count ?? 0}</Text>
                  </Pressable>
                  <Pressable style={s.action} onPress={() => toggleReelRepost(item)} accessibilityLabel="repost">
                    <Ionicons name="repeat" size={34} color={item.reel_reposts.some((row) => row.user_id === me) ? '#3DDC97' : '#FFFFFF'} />
                    <Text style={s.count}>{item.reel_reposts.length}</Text>
                  </Pressable>
                  <Pressable style={s.action} onPress={() => toggleReelSave(item)} accessibilityLabel="save">
                    <Ionicons name={item.reel_saves.some((row) => row.user_id === me) ? 'bookmark' : 'bookmark-outline'} size={30} color="#FFFFFF" />
                  </Pressable>
                  <Pressable style={s.action} onPress={() => Share.share({ message: item.video_url })} accessibilityLabel="share">
                    <Ionicons name="paper-plane-outline" size={30} color="#FFFFFF" />
                  </Pressable>
                  {item.user_id === me && (
                    <Pressable style={s.action} onPress={() => confirmRemoveReel(item)} accessibilityLabel="delete">
                      <Ionicons name="trash-outline" size={28} color="#FFFFFF" />
                    </Pressable>
                  )}
                </View>

                <View style={s.info} pointerEvents="box-none">
                  <Pressable style={s.who} onPress={() => item.user_id !== me && openUser(item.user_id)}>
                    <PersonAvatar url={item.profiles?.avatar_url} size={38} />
                    <Text style={s.name}>{item.profiles?.username ?? 'مستخدم'}</Text>
                  </Pressable>
                  {item.caption ? (
                    <Text style={s.caption} numberOfLines={3}>
                      {item.caption.split(/(#[^\s#]+)/).map((part, n) => (part.startsWith('#') ? <Text key={n} style={s.hash}>{part}</Text> : part))}
                    </Text>
                  ) : null}
                  {item.tags?.length ? (
                    <View style={s.tags}>
                      {item.tags.map((t) => (
                        <Pressable key={t.id} onPress={() => t.id !== me && openUser(t.id)}><Text style={s.hash}>@{t.name}</Text></Pressable>
                      ))}
                    </View>
                  ) : null}
                  <Text style={s.meta} numberOfLines={1}>
                    {[`♫ ${item.audio_title || 'الصوت الأصلي'}`, item.location && `📍 ${item.location}`, item.ai && '✨ AI',
                      item.audience === 'private' ? '🔒 أنا بس' : item.audience === 'followers' && '👥 للمتابعين'].filter(Boolean).join('   ')}
                  </Text>
                </View>
              </View>
            );
          }}
        />
      )}
      <View style={[s.header, { top: insets.top + 8 }]} pointerEvents="box-none">
        <Text style={s.title}>ريلز</Text>
        <Pressable style={s.plus} onPress={newReel} accessibilityLabel="new reel">
          <Ionicons name="add" size={26} color="#FFFFFF" />
        </Pressable>
      </View>
    </View>
  );
}

const shadow = { textShadowColor: 'rgba(0,0,0,0.8)', textShadowRadius: 6 };
const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#050B18', direction: 'ltr' },
  stage: { position: 'absolute' },
  middle: { position: 'absolute', alignSelf: 'center', top: '45%' },
  header: { position: 'absolute', left: 16, right: 16, flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'space-between', direction: 'ltr' },
  title: { color: '#FFFFFF', fontSize: 24, fontWeight: '800', ...shadow },
  plus: { width: 40, height: 40, borderRadius: 20, backgroundColor: 'rgba(13,20,33,0.7)', borderWidth: 1.5, borderColor: '#1C73FF', alignItems: 'center', justifyContent: 'center' },
  side: { position: 'absolute', left: 12, bottom: 24, gap: 16 },
  action: { alignItems: 'center' },
  count: { color: '#FFFFFF', fontSize: 13, fontWeight: '700', ...shadow },
  info: { position: 'absolute', right: 14, left: 68, bottom: 20, gap: 8, alignItems: 'flex-end' },
  who: { flexDirection: 'row-reverse', alignItems: 'center', gap: 10 },
  name: { color: '#FFFFFF', fontSize: 15, fontWeight: '800', ...shadow },
  caption: { color: '#FFFFFF', fontSize: 13.5, textAlign: 'right', ...shadow },
  hash: { color: '#7FD4FF', fontWeight: '700', ...shadow },
  tags: { flexDirection: 'row-reverse', flexWrap: 'wrap', gap: 8 },
  meta: { color: '#FFFFFF', fontSize: 12.5, textAlign: 'right', ...shadow },
  empty: { alignItems: 'center', justifyContent: 'center', backgroundColor: '#050B18' },
  emptyBox: { alignItems: 'center', gap: 8, padding: 30 },
  emptyTitle: { color: '#FFFFFF', fontSize: 17, fontWeight: '800' },
  muted: { color: '#A3ADC2', fontSize: 13 },
});
REVO_EOF
cat > 'app/src/components/reels-store.ts' <<'REVO_EOF'
import { File } from 'expo-file-system';
import { ImageManipulator, SaveFormat } from 'expo-image-manipulator';
import * as ImagePicker from 'expo-image-picker';
import { VideoThumbnail } from 'expo-video';
import { useSyncExternalStore } from 'react';
import { Alert } from 'react-native';
import { supabase } from '../lib/supabase';
import { deleteDraft, hasDraft, readDraft } from './drafts';
import { Overlay } from './overlays';
import { Clip } from './soundtrack';
import { addCoverStory } from './stories';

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
  audio: Clip[];
  audience: Audience;
  location: string | null;
  tags: Tag[];
  ai: boolean;
  audio_title: string | null;
  reel_likes: { user_id: string }[];
  reel_saves: { user_id: string }[];
  reel_reposts: { user_id: string }[];
  reel_comments: { count: number }[];
};
export type Audience = 'public' | 'followers' | 'private';
export type Tag = { id: string; name: string };
export type Meta = { caption: string; audience: Audience; location: string; tags: Tag[]; ai: boolean; audioTitle: string; story: boolean };
export const emptyMeta: Meta = { caption: '', audience: 'public', location: '', tags: [], ai: false, audioTitle: '', story: false };
export type Draft = { uri: string; duration: number; mime: string; saved?: { edit: Edit; meta: Meta } };
export type Edit = { start: number; end: number; speed: number; muted: boolean; overlays: Overlay[]; audio: Clip[] };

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

export function newReel() {
  if (!hasDraft()) return pickVideo();
  Alert.alert('عندك مسودة', 'بدك تكمل عليها؟', [
    { text: 'إلغاء', style: 'cancel' },
    { text: 'فيديو جديد', onPress: () => { pickVideo(); } },
    { text: 'المسودة', onPress: async () => {
      const saved = await readDraft();
      if (!saved) { deleteDraft(); return Alert.alert('', 'المسودة ما عادت موجودة'); }
      set({ draft: { ...saved.draft, saved: { edit: saved.edit, meta: saved.meta } } });
    } },
  ]);
}

async function pickVideo() {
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
    .select('id, user_id, video_url, cover_url, caption, duration, trim_start, trim_end, speed, muted, overlays, audio, audience, location, tags, ai, audio_title, profiles!reels_user_id_fkey(username, avatar_url), reel_likes(user_id), reel_saves(user_id), reel_reposts(user_id), reel_comments(count)')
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

export async function publishReel(draft: Draft, edit: Edit, duration: number, meta: Meta, frame: VideoThumbnail | null) {
  const { data: auth } = await supabase.auth.getSession();
  const id = auth.session?.user.id;
  if (!id) throw new Error('سجل الدخول من جديد');
  const profile = await supabase.from('profiles').upsert({ id });
  if (profile.error) throw profile.error;

  const bucket = supabase.storage.from('reels');
  const name = `${id}/${Date.now()}-${Math.random().toString(36).slice(2, 10)}`;
  const uploaded: string[] = [];
  const upload = async (path: string, bytes: Uint8Array, contentType: string) => {
    const { error } = await bucket.upload(path, bytes, { contentType });
    if (error) throw error;
    uploaded.push(path);
    return bucket.getPublicUrl(path).data.publicUrl;
  };

  try {
    const extension = draft.mime === 'video/quicktime' ? 'mov' : draft.mime === 'video/webm' ? 'webm' : 'mp4';
    const video = await upload(`${name}.${extension}`, await new File(draft.uri).bytes(), draft.mime);

    let cover: string | null = null;
    let bytes: Uint8Array | null = null;
    try {
      if (frame) {
        bytes = await coverBytes(frame);
        cover = await upload(`${name}.jpg`, bytes, 'image/jpeg');
      }
    } catch {
      // الغلاف اختياري، الريل بينتشر بدونه
    }

    const audio: Clip[] = [];
    for (const clip of edit.audio) {
      const type = clip.url.match(/\.(\w{2,5})$/)?.[1] ?? 'm4a';
      audio.push({ ...clip, url: await upload(`${name}-${clip.id}.${type}`, await new File(clip.url).bytes(), clip.mime) });
    }

    const { error } = await supabase.from('reels').insert({
      video_url: video,
      cover_url: cover,
      caption: meta.caption.trim() || null,
      location: meta.location.trim() || null,
      audio_title: meta.audioTitle.trim() || null,
      audience: meta.audience, tags: meta.tags, ai: meta.ai, audio,
      duration, trim_start: edit.start, trim_end: edit.end, speed: edit.speed, muted: edit.muted, overlays: edit.overlays,
    });
    if (error) throw error;

    if (meta.story && meta.audience === 'public' && bytes) {
      // الريل انتشر، فإذا فشلت القصة ما منرجع ننشره
      await addCoverStory(bytes).catch(() => Alert.alert('', 'انتشر الريل بس ما انضاف للقصة'));
    }
  } catch (e) {
    if (uploaded.length) await bucket.remove(uploaded);
    throw e;
  }
  if (draft.saved) deleteDraft();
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
  const paths = [reel.video_url, reel.cover_url, ...(reel.audio ?? []).map((clip) => clip.url)].map((url) => url?.split('/public/reels/')[1]).filter(Boolean) as string[];
  await supabase.storage.from('reels').remove(paths);
  set({ reels: state.reels.filter((r) => r.id !== reel.id) });
}

export const confirmRemoveReel = (reel: Reel) => Alert.alert('حذف الريل', 'متأكد بدك تحذف هالفيديو؟', [
  { text: 'إلغاء', style: 'cancel' },
  { text: 'حذف', style: 'destructive', onPress: () => { remove(reel); } },
]);
REVO_EOF
cat > 'app/src/components/stories.ts' <<'REVO_EOF'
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
REVO_EOF
cat > 'app/src/components/timeline.tsx' <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { Image } from 'expo-image';
import { VideoThumbnail } from 'expo-video';
import { useEffect, useRef, useState } from 'react';
import { PanResponder, Pressable, StyleSheet, Text, View } from 'react-native';
import { Overlay } from './overlays';
import { Edit } from './reels-store';
import { Clip } from './soundtrack';

export const PPS = 27; // عرض الثانية بالخط الزمني
const clamp = (v: number, min: number, max: number) => Math.min(max, Math.max(min, v));

type Move = { start: () => void; move: (seconds: number) => void; end: (seconds: number) => void };

// كل شي بينسحب بالخط الزمني بيستعمل هيدا
function useDrag(handlers: Move) {
  const live = useRef(handlers);
  useEffect(() => { live.current = handlers; });
  const [pan] = useState(() => PanResponder.create({
    onStartShouldSetPanResponder: () => true,
    onPanResponderTerminationRequest: () => false,
    onPanResponderGrant: () => live.current.start(),
    onPanResponderMove: (_, g) => live.current.move(g.dx / PPS),
    onPanResponderRelease: (_, g) => live.current.end(Math.abs(g.dx) < 4 ? 0 : g.dx / PPS),
  }));
  return pan.panHandlers;
}

// شريط النص: بينسحب كله، أو من طرفيه ليطول ويقصر
function Bar({ item, left, selected, duration, fixed, onSelect, onHold, onChange }: {
  item: Pick<Overlay, 'id' | 'text' | 'start' | 'end'>; fixed?: boolean; left: number; selected: boolean; duration: number;
  onSelect: () => void; onHold: () => void; onChange: (start: number, end: number, done: boolean) => void;
}) {
  const first = useRef({ start: item.start, end: item.end });
  const grab = () => { first.current = { start: item.start, end: item.end }; onHold(); };
  const values = (side: 'start' | 'end' | 'all', by: number): [number, number] => {
    const { start, end } = first.current;
    if (side === 'start') return [clamp(start + by, 0, end - 0.5), end];
    if (side === 'end') return [start, clamp(end + by, start + 0.5, duration)];
    // الصوت طوله ثابت وبس بينتقل
    const shift = clamp(by, -start, fixed ? duration - 0.5 - start : duration - end);
    return [start + shift, end + shift];
  };
  const handlers = (side: 'start' | 'end' | 'all'): Move => ({
    start: grab,
    move: (by) => onChange(...values(side, by), false),
    end: (by) => { onChange(...values(side, by), true); if (!by) onSelect(); },
  });
  const body = useDrag(handlers('all'));
  const head = useDrag(handlers('start'));
  const tail = useDrag(handlers('end'));
  const width = Math.max(14, (item.end - item.start) * PPS);

  return (
    <>
      <View {...body} style={[s.bar, fixed && s.sound, { left, width }, selected && s.barOn]} accessibilityLabel={'bar ' + item.text}>
        <Text style={s.barText} numberOfLines={1}>{item.text}</Text>
      </View>
      {selected && !fixed && (
        <>
          <View {...head} style={[s.grab, { left: left - 28 }]} accessibilityLabel="text start">
            <View style={[s.knob, s.knobStart]}><View style={s.grip} /></View>
          </View>
          <View {...tail} style={[s.grab, { left: left + width - 8 }]} accessibilityLabel="text end">
            <View style={[s.knob, s.knobEnd]}><Ionicons name="chevron-forward" size={13} color="#FFFFFF" /></View>
          </View>
        </>
      )}
    </>
  );
}

// النصوص اللي ما بتتقاطع بتقعد بنفس السطر
function lanes(items: Overlay[]) {
  const rows: Overlay[][] = [];
  [...items].sort((a, b) => a.start - b.start || a.id - b.id).forEach((item) => {
    const row = rows.find((r) => r.every((o) => item.start >= o.end - 0.01 || item.end <= o.start + 0.01));
    if (row) row.push(item);
    else rows.push([item]);
  });
  return rows;
}

type Props = {
  edit: Edit;
  duration: number;
  time: number;
  selected: number;
  frames: VideoThumbnail[];
  onPause: () => void;
  onSeek: (time: number) => void;
  onCommit: (edit: Edit) => void;
  onSelect: (id: number) => void;
  onText: () => void;
  onMusic: () => void;
  onSoon: () => void;
};

export default function Timeline({ edit: saved, duration, time, selected, frames, onPause, onSeek, onCommit, onSelect, onText, onMusic, onSoon }: Props) {
  const [width, setWidth] = useState(0);
  // أثناء السحب الخط الزمني بيوقف بمحله
  const [held, setHeld] = useState<{ edit: Edit; at: number } | null>(null);
  const edit = held?.edit ?? saved;
  const at = held?.at ?? time;
  const x = width / 2 - at * PPS;
  const total = duration * PPS;
  const marks = Array.from({ length: Math.floor(duration) + 4 }, (_, i) => i);

  const from = useRef(0);
  const scrub = useDrag({
    start: () => { from.current = time; onPause(); },
    move: (by) => onSeek(clamp(from.current - by, 0, duration)),
    end: () => {},
  });

  const hold = () => { onPause(); setHeld({ edit: saved, at: time }); };

  const first = useRef(saved);
  const trim = (side: 'start' | 'end'): Move => {
    const value = (by: number) => (side === 'start'
      ? clamp(first.current.start + by, 0, first.current.end - 1)
      : clamp(first.current.end + by, first.current.start + 1, duration));
    return {
      start: () => { first.current = saved; hold(); },
      move: (by) => { const v = value(by); onSeek(v); setHeld((h) => h && { ...h, edit: { ...first.current, [side]: v } }); },
      end: (by) => {
        const v = value(by);
        setHeld(null);
        if (v !== first.current[side]) onCommit({ ...first.current, [side]: v });
        onSeek(v);
      },
    };
  };
  const trimStart = useDrag(trim('start'));
  const trimEnd = useDrag(trim('end'));

  const change = (id: number) => (start: number, end: number, done: boolean) => {
    const next = { ...saved, overlays: saved.overlays.map((o) => (o.id === id ? { ...o, start, end } : o)) };
    if (!done) return setHeld((h) => h && { ...h, edit: next });
    setHeld(null);
    const old = saved.overlays.find((o) => o.id === id);
    if (old && (old.start !== start || old.end !== end)) { onCommit(next); onSelect(id); }
  };

  const clipEnd = (clip: Clip) => clip.start + clip.length * saved.speed;
  const moveClip = (id: number) => (start: number, _end: number, done: boolean) => {
    const next = { ...saved, audio: saved.audio.map((c) => (c.id === id ? { ...c, start } : c)) };
    if (!done) return setHeld((h) => h && { ...h, edit: next });
    setHeld(null);
    if (saved.audio.find((c) => c.id === id)?.start !== start) { onCommit(next); onSelect(id); }
  };

  // أقصى شي 3 أسطر، وسطر النص المختار دايماً منهم
  const rows = lanes(saved.overlays);
  const chosenRow = rows.findIndex((r) => r.some((o) => o.id === selected));
  const firstRow = clamp(chosenRow - 2, 0, Math.max(0, rows.length - 3));
  const visible = rows.slice(firstRow, firstRow + 3);

  return (
    <View style={s.timeline} onLayout={(e) => setWidth(e.nativeEvent.layout.width)} {...scrub}>
      <View style={s.ruler}>
        {marks.map((i) => (
          <Text key={i} style={[s.mark, { left: x + i * PPS - 16 }]}>{i % 2 ? `${i}s` : '•'}</Text>
        ))}
      </View>
      <View style={s.track}>
        <View style={[s.strip, { left: x, width: total }]}>
          {frames.map((frame, i) => <Image key={i} source={frame} style={{ width: total / frames.length, height: '100%' }} contentFit="cover" />)}
          <View style={[s.cut, { left: 0, width: edit.start * PPS }]} />
          <View style={[s.cut, { left: edit.end * PPS, right: 0 }]} />
        </View>
        <View pointerEvents="none" style={[s.selection, { left: x + edit.start * PPS, width: (edit.end - edit.start) * PPS }]} />
        <View {...trimStart} accessibilityLabel="trim start" style={[s.grab, s.tall, { left: x + edit.start * PPS - 28 }]}>
          <View style={[s.knob, s.knobStart, s.trim]}><View style={s.grip} /></View>
        </View>
        <View {...trimEnd} accessibilityLabel="trim end" style={[s.grab, s.tall, { left: x + edit.end * PPS - 8 }]}>
          <View style={[s.knob, s.knobEnd, s.trim]}><View style={s.grip} /></View>
        </View>
        <Pressable style={s.add} onPress={onSoon} accessibilityLabel="add clip">
          <Ionicons name="add" size={22} color="#FFFFFF" />
        </Pressable>
      </View>
      {saved.audio.length === 0 && (
        <Pressable style={s.lane} onPress={onMusic}>
          <Text style={s.laneText}>+   إضافة مقطع صوتي  ♫</Text>
        </Pressable>
      )}
      {saved.audio.map((original) => {
        const clip = edit.audio.find((c) => c.id === original.id) ?? original;
        const item = { id: clip.id, text: (clip.kind === 'voice' ? '🎙 ' : '♫ ') + clip.name, start: clip.start, end: clipEnd(clip) };
        return (
          <View key={clip.id} style={s.lane}>
            <Bar item={item} fixed left={x + clip.start * PPS} selected={clip.id === selected} duration={duration}
              onSelect={() => onSelect(clip.id)} onHold={hold} onChange={moveClip(clip.id)} />
          </View>
        );
      })}
      {visible.length === 0 && (
        <Pressable style={s.lane} onPress={onText}>
          <Text style={s.laneText}>+   إضافة نص  T</Text>
        </Pressable>
      )}
      {visible.map((row) => (
        <View key={row[0].id} style={s.lane}>
          {row.map((original) => {
            const item = edit.overlays.find((o) => o.id === original.id) ?? original;
            return (
              <Bar key={item.id} item={item} left={x + item.start * PPS} selected={item.id === selected} duration={duration}
                onSelect={() => onSelect(item.id)} onHold={hold} onChange={change(item.id)} />
            );
          })}
        </View>
      ))}
      <View pointerEvents="none" style={[s.playhead, { left: width / 2 - 1 }]} />
    </View>
  );
}

const s = StyleSheet.create({
  timeline: { borderTopWidth: 1, borderColor: '#1B2435', overflow: 'hidden', paddingBottom: 4 },
  ruler: { height: 24 },
  mark: { position: 'absolute', top: 5, width: 32, textAlign: 'center', color: '#7C879F', fontSize: 11 },
  track: { height: 50, backgroundColor: '#0D1421' },
  strip: { position: 'absolute', top: 2, height: 46, flexDirection: 'row', overflow: 'hidden', backgroundColor: '#17233C' },
  cut: { position: 'absolute', top: 0, bottom: 0, backgroundColor: 'rgba(5, 11, 24, 0.75)' },
  selection: { position: 'absolute', top: 0, height: 50, borderWidth: 2, borderColor: '#1C73FF', borderRadius: 8 },
  add: { position: 'absolute', right: 10, top: 8, width: 34, height: 34, borderRadius: 8, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  lane: { height: 34, marginTop: 5, backgroundColor: '#0D1421', justifyContent: 'center', alignItems: 'center' },
  laneText: { color: '#4FA3FF', fontSize: 13 },
  bar: { position: 'absolute', left: 0, top: 2, height: 30, borderRadius: 7, backgroundColor: '#2552A8', justifyContent: 'center', paddingHorizontal: 8 },
  sound: { backgroundColor: '#0E7C86' },
  barOn: { backgroundColor: '#1C73FF', borderWidth: 2, borderColor: '#7FD4FF' },
  barText: { color: '#FFFFFF', fontSize: 12, fontWeight: '700', textAlign: 'left' },
  grab: { position: 'absolute', top: 0, width: 36, height: 34, paddingHorizontal: 8, justifyContent: 'center' },
  tall: { height: 50 },
  knob: { width: 16, height: 30, borderRadius: 5, backgroundColor: '#4BC3FF', alignItems: 'center', justifyContent: 'center' },
  knobStart: { alignSelf: 'flex-end' },
  knobEnd: { alignSelf: 'flex-start' },
  trim: { backgroundColor: '#1C73FF' },
  grip: { width: 2, height: 12, backgroundColor: '#FFFFFF' },
  playhead: { position: 'absolute', top: 18, bottom: 0, width: 2, backgroundColor: '#FFFFFF' },
});
REVO_EOF
cat > 'app/src/components/video-editor.tsx' <<'REVO_EOF'
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { useEventListener } from 'expo';
import * as DocumentPicker from 'expo-document-picker';
import { useVideoPlayer, VideoThumbnail, VideoView } from 'expo-video';
import { useEffect, useState } from 'react';
import { Alert, Modal, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { writeDraft } from './drafts';
import Overlays, { Overlay } from './overlays';
import { closeDraft, Draft, Edit, emptyMeta, Meta, publishReel, useReels } from './reels-store';
import ShareScreen from './share-screen';
import Soundtrack, { audioLength, Clip } from './soundtrack';
import { go } from './tabs-state';
import TextEditor, { newText, TextDraft } from './text-editor';
import Timeline, { PPS } from './timeline';
import VoiceRecorder from './voice-recorder';

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');
const clamp = (v: number, min: number, max: number) => Math.min(max, Math.max(min, v));
const stickers = ['😂', '😍', '🔥', '❤️', '💙', '👏', '😎', '🥳', '😢', '😡', '👑', '✨', '⭐', '💯', '👍', '🙏', '🎉', '🎵', '📍', '⚡'];

type Tool = { label: string; icon: keyof typeof MaterialCommunityIcons.glyphMap; press: () => void; on?: boolean; off?: boolean };

export default function VideoEditor() {
  const { draft } = useReels();
  return draft ? <Editor key={draft.uri} draft={draft} /> : null;
}

function Editor({ draft }: { draft: Draft }) {
  const [duration, setDuration] = useState(draft.duration);
  const [history, setHistory] = useState<{ past: Edit[]; now: Edit; future: Edit[] }>(
    { past: [], now: draft.saved?.edit ?? { start: 0, end: draft.duration, speed: 1, muted: false, overlays: [], audio: [] }, future: [] });
  const [mode, setMode] = useState<'first' | 'edit'>('first');
  const [time, setTime] = useState(0);
  const [playing, setPlaying] = useState(true);
  const [frames, setFrames] = useState<VideoThumbnail[]>([]);
  const [area, setArea] = useState({ width: 0, height: 0 });
  const [panel, setPanel] = useState(false);
  const [sharing, setSharing] = useState(false);
  const [meta, setMeta] = useState<Meta>(draft.saved?.meta ?? emptyMeta);
  const [cover, setCover] = useState(-1);
  const [recording, setRecording] = useState(false);
  const [recordAt, setRecordAt] = useState(0);
  const [live, setLive] = useState(false);
  const [busy, setBusy] = useState(false);
  const [selected, setSelected] = useState(0);
  const [writing, setWriting] = useState<TextDraft | null>(null);
  const [picking, setPicking] = useState(false);
  const edit = history.now;
  const stageWidth = Math.min(area.width, (area.height * 9) / 16);
  const stageHeight = (stageWidth * 16) / 9;

  const player = useVideoPlayer(draft.uri, (p) => {
    p.timeUpdateEventInterval = 0.05;
    p.play();
  });

  const seek = (t: number) => { player.currentTime = t; setTime(t); };

  useEventListener(player, 'playingChange', ({ isPlaying }) => setPlaying(isPlaying));
  useEventListener(player, 'timeUpdate', ({ currentTime }) => {
    if (!player.playing) return;
    if (edit.end && currentTime >= edit.end - 0.03) { player.currentTime = edit.start; player.play(); }
    setTime(currentTime);
  });
  useEventListener(player, 'playToEnd', () => { seek(edit.start); player.play(); });
  useEventListener(player, 'sourceLoad', async ({ duration: length }) => {
    if (!length) return;
    setDuration(length);
    // لو الهاتف ما أعطى المدة وقت الاختيار
    setHistory((h) => (h.now.end ? h : { ...h, now: { ...h.now, end: length } }));
    const count = clamp(Math.ceil((length * PPS) / 36), 1, 30);
    try {
      setFrames(await player.generateThumbnailsAsync(
        Array.from({ length: count }, (_, i) => (i * length) / count), { maxWidth: 240 }));
    } catch {
      // الخط الزمني بيشتغل حتى بدون صور
    }
  });

  useEffect(() => {
    player.muted = edit.muted || live;
    player.playbackRate = edit.speed;
  }, [player, edit.muted, edit.speed, live]);

  const commit = (next: Edit) => setHistory((h) => ({ past: [...h.past, h.now], now: next, future: [] }));
  const undo = () => setHistory((h) => (h.past.length ? { past: h.past.slice(0, -1), now: h.past[h.past.length - 1], future: [h.now, ...h.future] } : h));
  const redo = () => setHistory((h) => (h.future.length ? { past: [...h.past, h.now], now: h.future[0], future: h.future.slice(1) } : h));

  const chosen = edit.overlays.find((o) => o.id === selected);
  const change = (id: number, values: Partial<Overlay>) =>
    commit({ ...edit, overlays: edit.overlays.map((o) => (o.id === id ? { ...o, ...values } : o)) });

  // الجديد بيبدأ من محل المؤشر ومدته 3 ثواني، وبتطوله بإصبعك
  function add(values: Omit<Overlay, 'id' | 'x' | 'y' | 'start' | 'end'>) {
    if (edit.overlays.length >= 10) return Alert.alert('', 'الحد 10 نصوص وملصقات');
    const id = Date.now();
    // من الشاشة الأولى بيضل طول الفيديو
    const start = mode === 'first' ? 0 : clamp(time, 0, Math.max(0, duration - 1));
    const end = mode === 'first' ? duration : Math.min(duration, start + 3);
    commit({ ...edit, overlays: [...edit.overlays, { id, x: 0.5, y: 0.45, start, end, ...values }] });
    setSelected(id);
    setPanel(false);
  }

  function write(id = 0) {
    player.pause();
    setWriting(newText(edit.overlays.find((o) => o.id === id)));
  }

  function finishWriting() {
    if (!writing) return;
    const { id, ...values } = writing;
    setWriting(null);
    const text = values.text.trim();
    if (!text) return;
    if (id) change(id, { ...values, text });
    else add({ ...values, text, sticker: false });
  }

  function remove() {
    commit({ ...edit, overlays: edit.overlays.filter((o) => o.id !== selected) });
    setSelected(0);
  }

  function repeat() {
    if (!chosen) return;
    if (edit.overlays.length >= 10) return Alert.alert('', 'الحد 10 نصوص وملصقات');
    const id = Date.now();
    commit({ ...edit, overlays: [...edit.overlays, { ...chosen, id, y: Math.min(0.95, chosen.y + 0.08) }] });
    setSelected(id);
  }

  // بيقسم النص لقطعتين عند المؤشر
  function split() {
    if (!chosen) return;
    if (time < chosen.start + 0.3 || time > chosen.end - 0.3) return Alert.alert('', 'حط المؤشر الأبيض بنص شريط النص');
    if (edit.overlays.length >= 10) return Alert.alert('', 'الحد 10 نصوص وملصقات');
    const id = Date.now();
    commit({ ...edit, overlays: [...edit.overlays.map((o) => (o.id === chosen.id ? { ...o, end: time } : o)), { ...chosen, id, start: time }] });
    setSelected(id);
  }

  const chosenClip = edit.audio.find((c) => c.id === selected);

  function addClip(clip: Omit<Clip, 'id'>) {
    const id = Date.now();
    commit({ ...edit, audio: [...edit.audio, { id, ...clip }] });
    setSelected(id);
    setPanel(false);
  }

  function room() {
    if (edit.audio.length < 3) return true;
    Alert.alert('', 'الحد 3 مقاطع صوتية');
    return false;
  }

  async function music() {
    if (!room()) return;
    player.pause();
    try {
      const result = await DocumentPicker.getDocumentAsync({ type: 'audio/*', copyToCacheDirectory: true });
      if (result.canceled) return;
      const file = result.assets[0];
      if ((file.size ?? 0) > 10 * 1024 * 1024) return Alert.alert('الملف كبير', 'الحد 10 ميغا');
      const length = await audioLength(file.uri);
      if (!length) return Alert.alert('', 'ما قدرت أقرأ هالملف الصوتي');
      addClip({ url: file.uri, length, start: edit.start, kind: 'music', name: file.name.replace(/\.\w+$/, '').slice(0, 40), mime: file.mimeType ?? 'audio/mpeg' });
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    }
  }

  function voice() {
    if (!room()) return;
    player.pause();
    const from = time >= edit.end - 0.5 ? edit.start : Math.max(time, edit.start);
    seek(from);
    setRecordAt(from);
    setSelected(0);
    setPanel(false);
    setRecording(true);
  }

  function recorded(url: string | null, length: number) {
    setLive(false);
    setRecording(false);
    player.pause();
    seek(recordAt);
    if (url) addClip({ url, length, start: recordAt, kind: 'voice', name: 'تعليق صوتي', mime: 'audio/mp4' });
  }

  function toggle() {
    if (playing) return player.pause();
    if (time < edit.start || time >= edit.end - 0.1) seek(edit.start);
    player.play();
  }

  function openEditor() {
    setMode('edit');
    setSelected(0);
    player.pause();
  }

  const share = () => { player.pause(); setSelected(0); setRecording(false); setSharing(true); };

  const leave = () => {
    if (busy || live) return;
    if (recording) return setRecording(false);
    if (writing) return setWriting(null);
    if (picking) return setPicking(false);
    if (sharing) return setSharing(false);
    if (mode === 'edit') { setSelected(0); setPanel(false); return setMode('first'); }
    Alert.alert('تجاهل الفيديو؟', 'رح تخسر التعديلات', [
      { text: 'متابعة التعديل', style: 'cancel' },
      { text: 'تجاهل', style: 'destructive', onPress: closeDraft },
    ]);
  };

  const coverIndex = cover >= 0 ? cover : duration ? Math.min(frames.length - 1, Math.floor((edit.start / duration) * frames.length)) : 0;

  async function send() {
    setBusy(true);
    player.pause();
    try {
      await publishReel(draft, edit, duration, meta, frames[coverIndex] ?? null);
      closeDraft();
      go('reels');
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
      setBusy(false);
    }
  }

  async function keep() {
    setBusy(true);
    try {
      await writeDraft(draft, edit, meta);
      closeDraft();
      Alert.alert('انحفظت المسودة', 'بتلاقيها لما تضغط + بصفحة الريلز');
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
      setBusy(false);
    }
  }

  const openStickers = () => { player.pause(); setPicking(true); };

  const firstTools: Tool[] = [
    { label: 'مقطع\nصوتي', icon: 'music-note-plus', press: music },
    { label: 'نص', icon: 'format-letter-case', press: () => write() },
    { label: 'التعليق\nالصوتي', icon: 'microphone-outline', press: voice },
    { label: 'الشروح\nالتوضيحية', icon: 'closed-caption-outline', press: soon },
    { label: 'ملصقات', icon: 'sticker-emoji', press: openStickers },
    { label: 'تراكب', icon: 'picture-in-picture-bottom-right', press: soon },
  ];
  const editTools: Tool[] = chosenClip
    ? [{ label: 'حذف', icon: 'trash-can-outline', press: () => { commit({ ...edit, audio: edit.audio.filter((c) => c.id !== selected) }); setSelected(0); } }]
    : chosen
    ? [
      { label: 'حذف', icon: 'trash-can-outline', press: remove },
      { label: 'تعديل', icon: 'pencil-outline', press: () => write(chosen.id), off: chosen.sticker },
      { label: 'تقسيم', icon: 'arrow-split-vertical', press: split },
      { label: 'تكرار', icon: 'content-copy', press: repeat },
      { label: 'نص', icon: 'format-letter-case', press: () => write() },
    ]
    : [
      { label: 'نص', icon: 'format-letter-case', press: () => write() },
      { label: 'ملصقات', icon: 'sticker-emoji', press: openStickers },
      { label: 'تعديلات', icon: 'tune-variant', press: () => setPanel(!panel), on: panel },
      { label: 'مقطع صوتي', icon: 'music-note-plus', press: music },
      { label: 'تعليق صوتي', icon: 'microphone-outline', press: voice },
      { label: 'الفلاتر', icon: 'circle-multiple-outline', press: soon },
      { label: 'تأثيرات', icon: 'auto-fix', press: soon },
    ];

  const toolButton = (tool: Tool) => (
    <Pressable key={tool.label} style={[s.tool, tool.off && s.off]} onPress={tool.press} disabled={tool.off}>
      <View style={[s.toolIcon, tool.on && s.chipOn]}>
        <MaterialCommunityIcons name={tool.icon} size={24} color={tool.on ? '#FFFFFF' : '#4FA3FF'} />
      </View>
      <Text style={s.toolText}>{tool.label}</Text>
    </Pressable>
  );

  const preview = (
    <View style={s.stage} onLayout={(e) => setArea({ width: e.nativeEvent.layout.width, height: e.nativeEvent.layout.height })}>
      {stageWidth > 0 && (
        <Pressable style={[s.preview, { width: stageWidth, height: stageHeight }]} onPress={() => (selected ? setSelected(0) : toggle())}>
          <VideoView player={player} style={StyleSheet.absoluteFill} contentFit="contain" nativeControls={false} surfaceType="textureView" />
          <Overlays items={edit.overlays} time={time} width={stageWidth} height={stageHeight}
            selected={selected} onSelect={(id) => { if (mode === 'first' && !edit.overlays.find((o) => o.id === id)?.sticker) write(id); setSelected(id); setPanel(false); }}
            onMove={(id, x, y) => { change(id, { x, y }); setSelected(id); }} />
        </Pressable>
      )}
    </View>
  );

  return (
    <Modal visible animationType="slide" onRequestClose={leave}>
      <SafeAreaView style={s.screen}>
        {mode === 'first' ? (
          <>
            {preview}
            <Pressable style={[s.round, s.close]} onPress={leave} accessibilityLabel="back">
              <Ionicons name="close" size={26} color="#FFFFFF" />
            </Pressable>
            {chosen?.sticker && (
              <Pressable style={s.removeSticker} onPress={remove}>
                <Ionicons name="trash-outline" size={18} color="#FF6B81" />
                <Text style={s.chipText}>حذف الملصق</Text>
              </Pressable>
            )}
            <Pressable style={s.up} onPress={openEditor} accessibilityLabel="open editor">
              <Ionicons name="chevron-up" size={28} color="#FFFFFF" />
            </Pressable>
            <ScrollView horizontal style={s.toolbar} contentContainerStyle={s.tools} showsHorizontalScrollIndicator={false}>
              {firstTools.map(toolButton)}
            </ScrollView>
            <View style={s.bottom}>
              <Pressable style={[s.big, s.secondary]} onPress={openEditor}>
                <Text style={s.publishText}>تعديل الفيديو</Text>
              </Pressable>
              <Pressable style={s.big} onPress={share}>
                <Text style={s.publishText}>التالي  →</Text>
              </Pressable>
            </View>
          </>
        ) : (
          <>
            <View style={s.top}>
              <Pressable style={s.round} onPress={share} accessibilityLabel="next">
                <Ionicons name="arrow-forward" size={24} color="#FFFFFF" />
              </Pressable>
              <Pressable style={s.round} onPress={leave} accessibilityLabel="collapse">
                <Ionicons name="chevron-down" size={26} color="#FFFFFF" />
              </Pressable>
            </View>
            {preview}
            <View style={s.controls}>
              <View style={s.history}>
                <Pressable style={[s.small, !history.future.length && s.off]} onPress={redo} accessibilityLabel="redo">
                  <Ionicons name="arrow-redo" size={20} color="#FFFFFF" />
                </Pressable>
                <Pressable style={[s.small, !history.past.length && s.off]} onPress={undo} accessibilityLabel="undo">
                  <Ionicons name="arrow-undo" size={20} color="#FFFFFF" />
                </Pressable>
              </View>
              <Text style={s.clock}>{Math.max(0, time - edit.start).toFixed(1)}s <Text style={s.dim}>/ {Math.max(0, edit.end - edit.start).toFixed(1)}s</Text></Text>
              <Pressable style={s.play} onPress={toggle} accessibilityLabel="play">
                <Ionicons name={playing ? 'pause' : 'play'} size={22} color="#FFFFFF" />
              </Pressable>
            </View>

            <Timeline edit={edit} duration={duration} time={time} selected={selected} frames={frames}
              onPause={() => player.pause()} onSeek={seek} onCommit={commit} onSelect={(id) => { setSelected(id); setPanel(false); }}
              onText={() => write()} onMusic={music} onSoon={soon} />

            {panel && !chosen && !chosenClip && (
              <View style={s.panel}>
                {[0.5, 1, 1.5, 2].map((speed) => (
                  <Pressable key={speed} style={[s.chip, edit.speed === speed && s.chipOn]} onPress={() => edit.speed !== speed && commit({ ...edit, speed })}>
                    <Text style={s.chipText}>{speed}x</Text>
                  </Pressable>
                ))}
                <Pressable style={[s.chip, edit.muted && s.chipOn]} onPress={() => commit({ ...edit, muted: !edit.muted })} accessibilityLabel="mute">
                  <Ionicons name={edit.muted ? 'volume-mute' : 'volume-high'} size={18} color="#FFFFFF" />
                </Pressable>
              </View>
            )}

            <View style={s.editBar}>
              <ScrollView horizontal style={s.toolbar} contentContainerStyle={s.tools} showsHorizontalScrollIndicator={false}>
                {editTools.map(toolButton)}
              </ScrollView>
              {(chosen || chosenClip) && (
                <Pressable style={s.backTool} onPress={() => setSelected(0)} accessibilityLabel="unselect">
                  <Ionicons name="chevron-back" size={28} color="#FFFFFF" />
                </Pressable>
              )}
            </View>
          </>
        )}

        <Soundtrack clips={edit.audio} time={time} playing={playing && !live} speed={edit.speed} />

        {recording && (
          <VoiceRecorder maxSeconds={Math.max(1, (edit.end - recordAt) / edit.speed)}
            onStart={() => { setLive(true); player.currentTime = recordAt; player.play(); }}
            onDone={recorded} onClose={() => setRecording(false)} />
        )}

        {writing && <TextEditor draft={writing} stageWidth={stageWidth} onChange={setWriting} onDone={finishWriting} />}

        {picking && (
          <View style={s.shade}>
            <Pressable style={{ flex: 1 }} onPress={() => setPicking(false)} />
            <View style={[s.sheet, s.stickers]}>
              {stickers.map((text) => (
                <Pressable key={text} onPress={() => { setPicking(false); add({ text, size: 0.18, color: '#FFFFFF', sticker: true }); }}>
                  <Text style={s.sticker}>{text}</Text>
                </Pressable>
              ))}
            </View>
          </View>
        )}

        {sharing && (
          <ShareScreen meta={meta} onChange={setMeta} frames={frames} cover={coverIndex} onCover={setCover} busy={busy}
            onBack={() => { setSharing(false); setMode('first'); player.play(); }} onDraft={keep} onShare={send} />
        )}
      </SafeAreaView>
    </Modal>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#050B18', direction: 'ltr' },
  top: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 18, paddingVertical: 6 },
  round: { width: 42, height: 42, borderRadius: 21, backgroundColor: 'rgba(16,26,46,0.85)', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 10px #1C73FF55' },
  close: { position: 'absolute', top: 48, right: 14 },
  stage: { flex: 1, minHeight: 120, alignItems: 'center', justifyContent: 'center', marginVertical: 4 },
  preview: { borderRadius: 16, borderWidth: 1.5, borderColor: '#1C73FF', overflow: 'hidden', backgroundColor: '#000000', boxShadow: '0 0 16px #1C73FF66' },
  up: { alignSelf: 'center', paddingHorizontal: 20 },
  bottom: { flexDirection: 'row', justifyContent: 'space-between', paddingHorizontal: 16, paddingVertical: 12 },
  big: { height: 50, borderRadius: 25, paddingHorizontal: 30, backgroundColor: '#1C73FF', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 12px #1C73FF77' },
  secondary: { backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', boxShadow: 'none' },
  removeSticker: { alignSelf: 'center', flexDirection: 'row-reverse', alignItems: 'center', gap: 6, paddingVertical: 4 },
  clock: { color: '#4BC3FF', fontSize: 15, fontWeight: '800' },
  dim: { color: '#7C879F', fontWeight: '400' },
  controls: { height: 46, flexDirection: 'row', alignItems: 'center', justifyContent: 'center' },
  history: { position: 'absolute', left: 14, flexDirection: 'row', gap: 8 },
  small: { width: 36, height: 36, borderRadius: 18, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  off: { opacity: 0.35 },
  play: { position: 'absolute', right: 14, width: 40, height: 40, borderRadius: 20, borderWidth: 1.5, borderColor: '#1C73FF', backgroundColor: '#101A2E', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 10px #1C73FF77' },
  panel: { flexDirection: 'row', justifyContent: 'center', gap: 10, paddingTop: 8 },
  chip: { minWidth: 52, height: 34, borderRadius: 17, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  chipOn: { backgroundColor: '#1C73FF', borderColor: '#4FA3FF' },
  chipText: { color: '#FFFFFF', fontSize: 13, fontWeight: '700' },
  editBar: { flexDirection: 'row', alignItems: 'flex-start' },
  backTool: { width: 48, height: 60, marginTop: 8, alignItems: 'center', justifyContent: 'center' },
  toolbar: { flexGrow: 0, flexShrink: 1, marginTop: 8 },
  tools: { paddingHorizontal: 8, gap: 5, flexGrow: 1, justifyContent: 'center' },
  tool: { width: 56, alignItems: 'center', gap: 4 },
  toolIcon: { width: 50, height: 48, borderRadius: 14, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  toolText: { color: '#FFFFFF', fontSize: 10.5, textAlign: 'center' },
  shade: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, justifyContent: 'flex-end', backgroundColor: 'rgba(0, 0, 0, 0.55)' },
  sheet: { backgroundColor: '#0D1421', borderTopLeftRadius: 24, borderTopRightRadius: 24, borderTopWidth: 1.5, borderColor: '#1C73FF', padding: 18, gap: 12 },
  stickers: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'center', gap: 14 },
  sticker: { fontSize: 38 },
  publishText: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
});
REVO_EOF
cat > 'app/src/components/drafts.ts' <<'REVO_EOF'
import { Directory, File, Paths } from 'expo-file-system';
import type { Draft, Edit, Meta } from './reels-store';

// مسودة وحدة محفوظة على الهاتف
const index = () => new File(Paths.document, 'reel-draft.json');
type Saved = { folder: string; draft: Draft; edit: Edit; meta: Meta };

export function hasDraft() {
  try { return index().exists; } catch { return false; }
}

export async function readDraft(): Promise<Saved | null> {
  try {
    const saved: Saved = JSON.parse(await index().text());
    return new File(saved.draft.uri).exists ? saved : null;
  } catch {
    return null;
  }
}

export function deleteDraft(keep = '') {
  try {
    for (const item of Paths.document.list()) {
      if (item instanceof Directory && item.name.startsWith('reel-draft-') && !item.name.startsWith(keep || '-')) item.delete();
    }
    if (!keep && index().exists) index().delete();
  } catch {
    // ما في شي لينحذف
  }
}

export async function writeDraft(draft: Draft, edit: Edit, meta: Meta) {
  // مجلد جديد كل مرة، حتى ما نمحي ملفات المسودة القديمة قبل ما ننسخها
  const folder = `reel-draft-${Date.now()}`;
  const dir = new Directory(Paths.document, folder);
  dir.create({ intermediates: true, idempotent: true });
  const keep = async (uri: string, name: string) => {
    const target = new File(dir, name + (uri.match(/\.\w{2,5}$/)?.[0] ?? ''));
    await new File(uri).copy(target);
    return target.uri;
  };
  const uri = await keep(draft.uri, 'video');
  const audio = [];
  for (const clip of edit.audio) audio.push({ ...clip, url: await keep(clip.url, `audio-${clip.id}`) });
  const saved: Saved = { folder, draft: { uri, duration: draft.duration, mime: draft.mime }, edit: { ...edit, audio }, meta };
  index().write(JSON.stringify(saved));
  deleteDraft(folder);
}
REVO_EOF
cat > 'app/src/components/share-screen.tsx' <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { Image } from 'expo-image';
import { VideoThumbnail } from 'expo-video';
import { useState } from 'react';
import { ActivityIndicator, KeyboardAvoidingView, Pressable, ScrollView, StyleSheet, Switch, Text, TextInput, View } from 'react-native';
import { supabase } from '../lib/supabase';
import { Meta } from './reels-store';

type Person = { id: string; username: string | null };
type Props = {
  meta: Meta;
  frames: VideoThumbnail[];
  cover: number;
  busy: boolean;
  onChange: (meta: Meta) => void;
  onCover: (index: number) => void;
  onBack: () => void;
  onDraft: () => void;
  onShare: () => void;
};

const audiences = [['public', 'الكل', 'earth'], ['followers', 'المتابعين', 'people'], ['private', 'أنا بس', 'lock-closed']] as const;

export default function ShareScreen({ meta, frames, cover, busy, onChange, onCover, onBack, onDraft, onShare }: Props) {
  const [covers, setCovers] = useState(false);
  const [tagging, setTagging] = useState(false);
  const [query, setQuery] = useState('');
  const [found, setFound] = useState<Person[]>([]);
  const change = (values: Partial<Meta>) => onChange({ ...meta, ...values });

  async function search(text: string) {
    setQuery(text);
    const clean = text.trim().replace(/[%_\\,]/g, '');
    if (!clean) return setFound([]);
    const { data } = await supabase.from('profiles').select('id, username').ilike('username', `%${clean}%`).limit(6);
    setFound((data ?? []) as Person[]);
  }

  function tag(person: Person) {
    if (meta.tags.length < 10 && !meta.tags.some((t) => t.id === person.id)) {
      change({ tags: [...meta.tags, { id: person.id, name: person.username ?? 'مستخدم' }] });
    }
    setQuery('');
    setFound([]);
  }

  return (
    <KeyboardAvoidingView behavior="padding" style={s.screen}>
      <View style={s.top}>
        <Pressable onPress={onBack} disabled={busy} hitSlop={12} accessibilityLabel="share back">
          <Ionicons name="arrow-forward" size={26} color="#FFFFFF" />
        </Pressable>
        <Text style={s.title}>مقطع ريلز جديد</Text>
      </View>

      <ScrollView contentContainerStyle={s.content} keyboardShouldPersistTaps="handled" pointerEvents={busy ? 'none' : 'auto'}>
        <View style={s.cover}>
          {frames[cover] && <Image source={frames[cover]} style={StyleSheet.absoluteFill} contentFit="cover" />}
          <Pressable style={[s.pill, { top: 10 }]} onPress={onBack}><Text style={s.pillText}>معاينة</Text></Pressable>
          <Pressable style={[s.pill, { bottom: 10 }]} onPress={() => setCovers(!covers)}><Text style={s.pillText}>تعديل الغلاف</Text></Pressable>
        </View>
        {covers && (
          <ScrollView horizontal contentContainerStyle={s.strip} showsHorizontalScrollIndicator={false}>
            {frames.length === 0 && <Text style={s.hint}>ما في لقطات للاختيار</Text>}
            {frames.map((frame, i) => (
              <Pressable key={i} onPress={() => onCover(i)} style={[s.frame, cover === i && s.frameOn]} accessibilityLabel={'cover ' + i}>
                <Image source={frame} style={s.fill} contentFit="cover" />
              </Pressable>
            ))}
          </ScrollView>
        )}

        <TextInput style={s.caption} placeholder="اكتب شرحاً توضيحياً وأضف هاشتاغ..." placeholderTextColor="#7C879F"
          multiline maxLength={500} value={meta.caption} onChangeText={(caption) => change({ caption })} />
        <Pressable style={s.chip} onPress={() => change({ caption: `${meta.caption}${meta.caption && !meta.caption.endsWith(' ') ? ' ' : ''}#` })}>
          <Text style={s.chipText}>#  علامات الهاشتاغ</Text>
        </Pressable>

        <Pressable style={s.line} onPress={() => setTagging(!tagging)}>
          <Ionicons name="person-add-outline" size={22} color="#FFFFFF" />
          <Text style={s.label}>إشارة إلى الأشخاص</Text>
        </Pressable>
        {meta.tags.length > 0 && (
          <View style={s.tags}>
            {meta.tags.map((t) => (
              <Pressable key={t.id} style={s.chip} onPress={() => change({ tags: meta.tags.filter((o) => o.id !== t.id) })}>
                <Text style={s.chipText}>@{t.name}  ✕</Text>
              </Pressable>
            ))}
          </View>
        )}
        {tagging && (
          <View style={s.search}>
            <TextInput style={s.input} placeholder="ابحث باسم المستخدم" placeholderTextColor="#7C879F" autoCapitalize="none" value={query} onChangeText={search} />
            {found.map((person) => (
              <Pressable key={person.id} style={s.person} onPress={() => tag(person)}>
                <Text style={s.label}>@{person.username}</Text>
              </Pressable>
            ))}
          </View>
        )}

        <View style={s.line}>
          <Ionicons name="location-outline" size={22} color="#FFFFFF" />
          <TextInput style={s.inline} placeholder="إضافة موقع (اكتبه)" placeholderTextColor="#7C879F" maxLength={80}
            value={meta.location} onChangeText={(location) => change({ location })} />
        </View>
        <View style={s.line}>
          <Ionicons name="musical-notes-outline" size={22} color="#FFFFFF" />
          <TextInput style={s.inline} placeholder="تسمية المقطع الصوتي (الصوت الأصلي)" placeholderTextColor="#7C879F" maxLength={80}
            value={meta.audioTitle} onChangeText={(audioTitle) => change({ audioTitle })} />
        </View>

        <View style={s.line}>
          <Ionicons name="eye-outline" size={22} color="#FFFFFF" />
          <Text style={s.label}>الجمهور</Text>
        </View>
        <View style={s.tags}>
          {audiences.map(([value, label, icon]) => (
            <Pressable key={value} style={[s.chip, s.choice, meta.audience === value && s.chipOn]} onPress={() => change({ audience: value })}>
              <Ionicons name={icon} size={15} color="#FFFFFF" />
              <Text style={s.chipText}>{label}</Text>
            </Pressable>
          ))}
        </View>

        <View style={s.line}>
          <Ionicons name="sparkles-outline" size={22} color="#FFFFFF" />
          <Text style={s.label}>إضافة علامة AI</Text>
          <Switch value={meta.ai} onValueChange={(ai) => change({ ai })} trackColor={{ true: '#1C73FF', false: '#2B3B5C' }} thumbColor="#FFFFFF" />
        </View>
        {meta.audience === 'public' && (
          <View style={s.line}>
            <Ionicons name="add-circle-outline" size={22} color="#FFFFFF" />
            <Text style={s.label}>إضافة الغلاف إلى قصتك</Text>
            <Switch value={meta.story} onValueChange={(story) => change({ story })} trackColor={{ true: '#1C73FF', false: '#2B3B5C' }} thumbColor="#FFFFFF" />
          </View>
        )}
      </ScrollView>

      <View style={s.bottom}>
        <Pressable style={[s.button, s.secondary]} onPress={onDraft} disabled={busy}>
          <Text style={s.buttonText}>حفظ كمسودة</Text>
        </Pressable>
        <Pressable style={s.button} onPress={onShare} disabled={busy}>
          {busy ? <ActivityIndicator color="#FFFFFF" /> : <Text style={s.buttonText}>مشاركة</Text>}
        </Pressable>
      </View>
    </KeyboardAvoidingView>
  );
}

const s = StyleSheet.create({
  screen: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, backgroundColor: '#050B18', direction: 'ltr' },
  top: { flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 18, paddingVertical: 12 },
  title: { color: '#FFFFFF', fontSize: 19, fontWeight: '800' },
  content: { padding: 16, gap: 14 },
  cover: { alignSelf: 'center', width: 150, height: 262, borderRadius: 18, overflow: 'hidden', backgroundColor: '#000000', borderWidth: 1.5, borderColor: '#1C73FF' },
  fill: { width: '100%', height: '100%' },
  pill: { position: 'absolute', alignSelf: 'center', backgroundColor: 'rgba(16,26,46,0.9)', borderRadius: 12, paddingHorizontal: 14, paddingVertical: 7 },
  pillText: { color: '#FFFFFF', fontSize: 12.5, fontWeight: '700' },
  strip: { gap: 8, flexGrow: 1, justifyContent: 'center' },
  frame: { width: 44, height: 72, borderRadius: 8, overflow: 'hidden', borderWidth: 2, borderColor: 'transparent', backgroundColor: '#17233C' },
  frameOn: { borderColor: '#4FA3FF' },
  caption: { minHeight: 70, color: '#FFFFFF', fontSize: 15, textAlign: 'right', textAlignVertical: 'top', borderBottomWidth: 1, borderColor: '#1B2435' },
  chip: { alignSelf: 'flex-end', backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', borderRadius: 12, paddingHorizontal: 14, paddingVertical: 9 },
  chipOn: { backgroundColor: '#1C73FF', borderColor: '#4FA3FF' },
  chipText: { color: '#FFFFFF', fontSize: 13, fontWeight: '700' },
  choice: { flexDirection: 'row-reverse', alignItems: 'center', gap: 6 },
  line: { flexDirection: 'row-reverse', alignItems: 'center', gap: 12, minHeight: 44 },
  label: { flex: 1, color: '#FFFFFF', fontSize: 15, textAlign: 'right' },
  inline: { flex: 1, color: '#FFFFFF', fontSize: 14.5, textAlign: 'right', padding: 0 },
  tags: { flexDirection: 'row-reverse', flexWrap: 'wrap', gap: 8 },
  search: { gap: 4 },
  input: { backgroundColor: '#0D1421', color: '#FFFFFF', borderRadius: 12, borderWidth: 1, borderColor: '#2B3B5C', padding: 12, textAlign: 'right' },
  person: { flexDirection: 'row-reverse', paddingVertical: 10, paddingHorizontal: 8 },
  hint: { color: '#A3ADC2', fontSize: 12.5 },
  bottom: { flexDirection: 'row', gap: 10, padding: 14, borderTopWidth: 1, borderColor: '#1B2435' },
  button: { flex: 1, height: 50, borderRadius: 14, backgroundColor: '#1C73FF', alignItems: 'center', justifyContent: 'center' },
  secondary: { backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C' },
  buttonText: { color: '#FFFFFF', fontSize: 15, fontWeight: '800' },
});
REVO_EOF
cat > 'app/src/components/soundtrack.tsx' <<'REVO_EOF'
import { createAudioPlayer, useAudioPlayer } from 'expo-audio';
import { useEffect } from 'react';

// صوت مضاف فوق الفيديو: مقطع من الهاتف أو تعليق صوتي. start بتوقيت الفيديو، و length طول الصوت
export type Clip = { id: number; url: string; start: number; length: number; kind: 'music' | 'voice'; name: string; mime: string };

type Props = { time: number; playing: boolean; speed: number };

function ClipPlayer({ clip, time, playing, speed }: Props & { clip: Clip }) {
  const player = useAudioPlayer(clip.url);
  useEffect(() => {
    const offset = (time - clip.start) / speed;
    if (!playing || offset < 0 || offset >= clip.length) {
      if (player.playing) player.pause();
      return;
    }
    // منصلح التأخير بس إذا صار واضح، حتى ما يقطّع الصوت
    if (Math.abs(player.currentTime - offset) > 0.35) player.seekTo(offset).catch(() => {});
    if (!player.playing) player.play();
  }, [player, clip.start, clip.length, time, playing, speed]);
  return null;
}

export default function Soundtrack({ clips, ...rest }: Props & { clips: Clip[] }) {
  if (!Array.isArray(clips)) return null;
  return <>{clips.map((clip) => <ClipPlayer key={clip.id} clip={clip} {...rest} />)}</>;
}

export async function audioLength(uri: string) {
  const player = createAudioPlayer(uri);
  try {
    for (let i = 0; i < 50; i++) {
      if (player.isLoaded && player.duration > 0) return player.duration;
      await new Promise((done) => setTimeout(done, 100));
    }
    return 0;
  } finally {
    player.remove();
  }
}
REVO_EOF
cat > 'app/src/components/voice-recorder.tsx' <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { RecordingPresets, requestRecordingPermissionsAsync, setAudioModeAsync, useAudioRecorder } from 'expo-audio';
import { useEffect, useRef, useState } from 'react';
import { Alert, Pressable, StyleSheet, Text, View } from 'react-native';

type Props = {
  maxSeconds: number;
  onStart: () => void;
  onDone: (uri: string | null, seconds: number) => void;
  onClose: () => void;
};

export default function VoiceRecorder({ maxSeconds, onStart, onDone, onClose }: Props) {
  const recorder = useAudioRecorder(RecordingPresets.HIGH_QUALITY);
  const [recording, setRecording] = useState(false);
  const [seconds, setSeconds] = useState(0);
  const began = useRef(0);
  const working = useRef(false);

  async function start() {
    if (working.current) return;
    working.current = true;
    try {
      const permission = await requestRecordingPermissionsAsync();
      if (!permission.granted) return Alert.alert('الميكروفون', 'لازم تسمح للتطبيق يستعمل الميكروفون');
      await setAudioModeAsync({ allowsRecording: true, playsInSilentMode: true });
      await recorder.prepareToRecordAsync();
      recorder.record();
      began.current = Date.now();
      setSeconds(0);
      setRecording(true);
      onStart();
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    } finally {
      working.current = false;
    }
  }

  async function stop() {
    if (working.current) return;
    working.current = true;
    const length = (Date.now() - began.current) / 1000;
    try {
      await recorder.stop();
      await setAudioModeAsync({ allowsRecording: false, playsInSilentMode: true });
      setRecording(false);
      onDone(length >= 0.5 ? recorder.uri : null, Math.min(length, maxSeconds));
    } catch (e: any) {
      setRecording(false);
      onDone(null, 0);
      Alert.alert('خطأ', e.message);
    } finally {
      working.current = false;
    }
  }

  const latestStop = useRef(stop);
  useEffect(() => { latestStop.current = stop; });

  // بيوقف لحاله لما يخلص الفيديو
  useEffect(() => {
    if (!recording) return;
    const timer = setInterval(() => {
      const passed = (Date.now() - began.current) / 1000;
      setSeconds(passed);
      if (passed >= maxSeconds) latestStop.current();
    }, 100);
    return () => clearInterval(timer);
  }, [recording, maxSeconds]);

  return (
    <View style={s.box}>
      <Text style={s.title}>{recording ? `عم يسجل... ${seconds.toFixed(1)}s` : 'التعليق الصوتي'}</Text>
      <Text style={s.hint}>{recording ? 'اضغط المربع لتوقف' : 'التسجيل بيبدأ من محل المؤشر بالفيديو'}</Text>
      <Pressable style={[s.mic, recording && s.stop]} onPress={recording ? stop : start} accessibilityLabel="record">
        <Ionicons name={recording ? 'stop' : 'mic'} size={32} color="#FFFFFF" />
      </Pressable>
      {!recording && <Pressable onPress={onClose} hitSlop={10}><Text style={s.hint}>إغلاق</Text></Pressable>}
    </View>
  );
}

const s = StyleSheet.create({
  box: { position: 'absolute', left: 0, right: 0, bottom: 0, alignItems: 'center', gap: 10, padding: 18, backgroundColor: '#0D1421', borderTopLeftRadius: 24, borderTopRightRadius: 24, borderTopWidth: 1.5, borderColor: '#1C73FF' },
  title: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
  hint: { color: '#A3ADC2', fontSize: 12.5 },
  mic: { width: 68, height: 68, borderRadius: 34, backgroundColor: '#1C73FF', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 16px #1C73FF88' },
  stop: { backgroundColor: '#FF3B6B', boxShadow: '0 0 16px #FF3B6B88' },
});
REVO_EOF
git add app/src app/package.json app/package-lock.json app/app.json
git rm -q --ignore-unmatch revo-share.sh
git commit -qm "reels: share screen, drafts, audience, voiceover and audio clips"
echo "✅ تم التحديث"
