set -e
test -d app/src || { echo "❌ شغّل الأمر من مجلد revo-"; exit 1; }
cat > app/src/app/_layout.tsx <<'REVO_EOF'
import { Session } from '@supabase/supabase-js';
import { useEffect, useState } from 'react';
import { BackHandler, StyleSheet, View } from 'react-native';
import Chat from '../components/chat';
import { clearChats, watchMessages } from '../components/chats';
import Comments from '../components/comments';
import Login from '../components/login';
import { clearStories } from '../components/stories';
import StoryViewer from '../components/story-viewer';
import NewPost from '../components/new-post';
import { clearPosts } from '../components/posts';
import TabBar from '../components/tab-bar';
import UserView from '../components/user-view';
import { go, useTab } from '../components/tabs-state';
import { supabase } from '../lib/supabase';
import Home from './index';
import Messages from './messages';
import Profile from './profile';
import Reels from './reels';
import Search from './search';

const screens = [['index', Home], ['profile', Profile], ['search', Search], ['messages', Messages], ['reels', Reels]] as const;

export default function Layout() {
  const [session, setSession] = useState<Session | null>(null);
  const tab = useTab();

  useEffect(() => {
    const { data } = supabase.auth.onAuthStateChange((event, value) => {
      if (event === 'SIGNED_OUT') { go('index'); clearPosts(); clearChats(); clearStories(); }
      setSession(value);
    });
    return () => data.subscription.unsubscribe();
  }, []);

  const userId = session?.user.id;
  useEffect(() => (userId ? watchMessages() : undefined), [userId]);

  // زر الرجوع بالأندرويد يرجع للرئيسية
  useEffect(() => {
    const back = BackHandler.addEventListener('hardwareBackPress', () => {
      if (tab === 'index') return false;
      go('index');
      return true;
    });
    return () => back.remove();
  }, [tab]);

  if (!session) return <Login />;

  // كل الصفحات تبقى محمّلة، فالتنقل بينها فوري
  return (
    <View style={s.app}>
      {screens.map(([name, Screen]) => (
        <View key={name} style={[s.page, name !== tab && s.hidden]}>
          <Screen />
        </View>
      ))}
      <TabBar />
      <NewPost />
      <Comments />
      <UserView />
      <Chat />
      <StoryViewer />
    </View>
  );
}

const s = StyleSheet.create({
  app: { flex: 1, backgroundColor: '#05031A' },
  page: { flex: 1 },
  hidden: { display: 'none' },
});
REVO_EOF
cat > app/src/app/index.tsx <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { useEffect, useRef, useState } from 'react';
import { Alert, Animated, Image, Pressable, RefreshControl, ScrollView, StyleSheet, Text, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { bigHeart } from '../components/big-heart';
import Header from '../components/header';
import StoryRow from '../components/story-row';
import { img } from '../components/icons';
import { confirmRemove, loadPosts, openComments, openNewPost, openUser, Post, toggleLike, toggleRepost, toggleSave, usePosts } from '../components/posts';

const C = { bg: '#05031A', card: '#0D0A24', purple: '#8B1CFF', text: '#FFFFFF', muted: '#A7A3C2' };

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');

function Card({ post, me }: { post: Post; me: string }) {
  const name = post.profiles?.username || 'مستخدم REVO';
  const mine = post.user_id === me;
  const liked = post.likes.some((l) => l.user_id === me);
  const count = post.comments[0]?.count ?? 0;
  const lastTap = useRef(0);

  const saved = post.saves.some((row) => row.user_id === me);
  const reposted = post.reposts.some((row) => row.user_id === me);
  const [pop] = useState(() => new Animated.Value(0));

  // كبستين على الصورة = لايك + قلب كبير
  function tapPhoto() {
    const now = Date.now();
    if (now - lastTap.current > 300) {
      lastTap.current = now;
      return;
    }
    lastTap.current = 0;
    if (!liked) toggleLike(post);
    pop.setValue(0);
    Animated.sequence([
      Animated.spring(pop, { toValue: 1, friction: 4, tension: 120, useNativeDriver: true }),
      Animated.delay(350),
      Animated.timing(pop, { toValue: 2, duration: 300, useNativeDriver: true }),
    ]).start();
  }
  const heart = {
    opacity: pop.interpolate({ inputRange: [0, 0.2, 1, 2], outputRange: [0, 1, 1, 0], extrapolate: 'clamp' }),
    transform: [
      { translateY: pop.interpolate({ inputRange: [0, 1, 2], outputRange: [0, 0, -120], extrapolate: 'clamp' }) },
      { scale: pop.interpolate({ inputRange: [0, 1, 2], outputRange: [0.2, 1, 0.8] }) },
    ],
  };
  return (
    <View style={s.card}>
      <View style={s.row}>
        <Pressable style={s.author} onPress={() => !mine && openUser(post.user_id)}>
          {post.profiles?.avatar_url
            ? <Image source={{ uri: post.profiles.avatar_url }} style={s.avatar} />
            : <View style={s.avatar}><Ionicons name="person" size={18} color={C.muted} /></View>}
          <Text style={s.bold}>{name}</Text>
        </Pressable>
        {mine && (
          <Pressable onPress={() => confirmRemove(post)} hitSlop={12}>
            <Ionicons name="ellipsis-vertical" size={20} color={C.text} />
          </Pressable>
        )}
      </View>
      <Pressable onPress={tapPhoto}>
        <Image source={{ uri: post.image_url }} style={s.photo} />
        <View style={s.overlay} pointerEvents="none">
          <Animated.Image source={{ uri: bigHeart }} style={[s.bigHeart, heart]} />
        </View>
      </Pressable>
      <View style={s.row}>
        <View style={s.icons}>
          <Pressable onPress={() => toggleLike(post)} hitSlop={8} style={s.action} accessibilityLabel="like">
            <Ionicons name={liked ? 'heart' : 'heart-outline'} size={26} color={liked ? C.purple : C.text} />
            {post.likes.length > 0 && <Text style={s.bold}>{post.likes.length}</Text>}
          </Pressable>
          <Pressable onPress={() => openComments(post.id)} hitSlop={8} style={s.action} accessibilityLabel="comments">
            <Ionicons name="chatbubble-outline" size={24} color={C.text} />
            {count > 0 && <Text style={s.bold}>{count}</Text>}
          </Pressable>
          <Pressable onPress={() => toggleRepost(post)} hitSlop={8} style={s.action} accessibilityLabel="repost">
            <Ionicons name="repeat" size={26} color={reposted ? '#3DDC84' : C.text} />
            {post.reposts.length > 0 && <Text style={s.bold}>{post.reposts.length}</Text>}
          </Pressable>
        </View>
        <Pressable onPress={() => toggleSave(post)} hitSlop={8} accessibilityLabel="save">
          <Ionicons name={saved ? 'bookmark' : 'bookmark-outline'} size={24} color={saved ? '#B26BFF' : C.text} />
        </Pressable>
      </View>
      {post.caption ? <Text style={s.caption}>{post.caption}</Text> : null}
    </View>
  );
}

export default function Home() {
  const { posts, me, loading } = usePosts();

  useEffect(() => { loadPosts(); }, []);

  return (
    <SafeAreaView style={s.screen} edges={['top', 'left', 'right']}>
      <Header
        left={
          <Pressable onPress={soon} hitSlop={10} accessibilityLabel="notifications">
            <Ionicons name="heart-outline" size={30} color={C.text} />
          </Pressable>
        }
        right={
          <Pressable onPress={openNewPost} hitSlop={10} style={s.plus} accessibilityLabel="add">
            <Ionicons name="add" size={22} color={C.text} />
          </Pressable>
        }
      />
      <ScrollView refreshControl={<RefreshControl refreshing={loading} onRefresh={loadPosts} tintColor={C.purple} colors={[C.purple]} progressBackgroundColor={C.card} />}>
        <StoryRow />
        {posts.map((post) => <Card key={post.id} post={post} me={me} />)}
        {posts.length === 0 && !loading && (
          <Pressable style={s.empty} onPress={openNewPost}>
            <Image source={{ uri: img.camera }} style={s.camera} />
            <Text style={s.bold}>لا توجد منشورات بعد</Text>
            <Text style={s.small}>اضغط لتنشر أول صورة</Text>
          </Pressable>
        )}
      </ScrollView>
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: C.bg },
  plus: { borderWidth: 2, borderColor: C.text, borderRadius: 8, padding: 2 },
  small: { color: C.text, fontSize: 11 },
  card: { marginBottom: 10 },
  row: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', padding: 12 },
  author: { flexDirection: 'row', alignItems: 'center', gap: 10 },
  avatar: { width: 34, height: 34, borderRadius: 17, borderWidth: 1.5, borderColor: C.purple, alignItems: 'center', justifyContent: 'center' },
  bold: { color: C.text, fontWeight: '700' },
  photo: { width: '100%', aspectRatio: 1 },
  overlay: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, alignItems: 'center', justifyContent: 'center' },
  bigHeart: { width: 120, height: 120 },
  icons: { flexDirection: 'row', alignItems: 'center', gap: 18 },
  action: { flexDirection: 'row', alignItems: 'center', gap: 5 },
  caption: { color: C.text, paddingHorizontal: 12, paddingBottom: 14, textAlign: 'right' },
  empty: { margin: 16, minHeight: 220, alignItems: 'center', justifyContent: 'center', gap: 8, borderRadius: 16, borderWidth: 1, borderStyle: 'dashed', borderColor: '#35305C', backgroundColor: C.card },
  camera: { width: 52, height: 52, tintColor: '#B26BFF' },
});
REVO_EOF
cat > app/src/components/stories.ts <<'REVO_EOF'
import * as ImagePicker from 'expo-image-picker';
import { useSyncExternalStore } from 'react';
import { Alert } from 'react-native';
import { supabase } from '../lib/supabase';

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
  const result = await ImagePicker.launchImageLibraryAsync({ mediaTypes: ['images'], quality: 0.6, base64: true });
  if (result.canceled) return;
  set({ uploading: true });
  try {
    const image = result.assets[0];
    const { data: auth } = await supabase.auth.getSession();
    const id = auth.session!.user.id;
    const profile = await supabase.from('profiles').upsert({ id });
    if (profile.error) throw profile.error;
    const path = `${id}/story-${Date.now()}.jpg`;
    const bytes = Uint8Array.from(atob(image.base64!), (c) => c.charCodeAt(0));
    const bucket = supabase.storage.from('posts');
    const upload = await bucket.upload(path, bytes, { contentType: image.mimeType ?? 'image/jpeg' });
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
cat > app/src/components/story-row.tsx <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { LinearGradient } from 'expo-linear-gradient';
import { useEffect } from 'react';
import { ActivityIndicator, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import PersonAvatar from './person-avatar';
import { usePosts } from './posts';
import { addStory, loadStories, openStories, useStories } from './stories';
import { useTab } from './tabs-state';

function Ring({ url, fresh }: { url?: string | null; fresh: boolean }) {
  return (
    <LinearGradient colors={fresh ? ['#4FA3FF', '#8B1CFF', '#E04BFF'] : ['#35305C', '#35305C']} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={s.ring}>
      <View style={s.inner}><PersonAvatar url={url} size={56} /></View>
    </LinearGradient>
  );
}

export default function StoryRow() {
  const { stories, me, myAvatar, uploading, seen } = useStories();
  const { following, loading } = usePosts();
  const tab = useTab();

  useEffect(() => { if (tab === 'index' && !loading) loadStories(); }, [tab, loading]);

  const mine = stories.filter((story) => story.user_id === me);
  const others = [...new Set(stories.map((story) => story.user_id))].filter((id) => id !== me && following.includes(id));
  const fresh = (id: string) => stories.some((story) => story.user_id === id && !seen.includes(story.id));

  return (
    <ScrollView horizontal showsHorizontalScrollIndicator={false} style={s.flip} contentContainerStyle={s.row}>
      <View style={[s.item, s.flip]}>
        <Pressable onPress={() => (mine.length ? openStories(me) : addStory())} accessibilityLabel="my story">
          {mine.length
            ? <Ring url={myAvatar} fresh={fresh(me)} />
            : <View style={s.empty}><PersonAvatar url={myAvatar} size={60} /></View>}
        </Pressable>
        <Pressable style={s.plus} onPress={addStory} hitSlop={10} accessibilityLabel="add story">
          {uploading ? <ActivityIndicator size="small" color="#FFFFFF" /> : <Ionicons name="add" size={16} color="#FFFFFF" />}
        </Pressable>
        <Text style={s.name}>قصتك</Text>
      </View>
      {others.map((id) => {
        const person = stories.find((story) => story.user_id === id)?.profiles;
        return (
          <Pressable key={id} style={[s.item, s.flip]} onPress={() => openStories(id)}>
            <Ring url={person?.avatar_url} fresh={fresh(id)} />
            <Text style={s.name} numberOfLines={1}>{person?.username || 'REVO'}</Text>
          </Pressable>
        );
      })}
    </ScrollView>
  );
}

const s = StyleSheet.create({
  flip: { transform: [{ scaleX: -1 }] },
  row: { paddingHorizontal: 12, paddingVertical: 10, gap: 14 },
  item: { alignItems: 'center', width: 68, gap: 4 },
  ring: { width: 66, height: 66, borderRadius: 33, padding: 2.5 },
  inner: { flex: 1, borderRadius: 31, backgroundColor: '#05031A', alignItems: 'center', justifyContent: 'center' },
  empty: { width: 66, height: 66, alignItems: 'center', justifyContent: 'center' },
  plus: { position: 'absolute', top: 44, right: 0, width: 24, height: 24, borderRadius: 12, backgroundColor: '#8B1CFF', borderWidth: 2, borderColor: '#05031A', alignItems: 'center', justifyContent: 'center' },
  name: { color: '#FFFFFF', fontSize: 11 },
});
REVO_EOF
cat > app/src/components/story-viewer.tsx <<'REVO_EOF'
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, Alert, Animated, Easing, Image, KeyboardAvoidingView, Modal, Pressable, StyleSheet, Text, TextInput, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { sendMessage } from './chats';
import PersonAvatar from './person-avatar';
import { closeStories, deleteStory, markSeen, Story, toggleStoryLike, useStories } from './stories';

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');
const DURATION = 5000;

function ago(iso: string) {
  const minutes = Math.floor((Date.now() - new Date(iso).getTime()) / 60000);
  if (minutes < 1) return 'الآن';
  if (minutes < 60) return `منذ ${minutes} د`;
  const hours = Math.floor(minutes / 60);
  if (hours === 1) return 'منذ ساعة';
  if (hours === 2) return 'منذ ساعتين';
  return `منذ ${hours} ${hours <= 10 ? 'ساعات' : 'ساعة'}`;
}

function Player({ list, me }: { list: Story[]; me: string }) {
  const insets = useSafeAreaInsets();
  const [index, setIndex] = useState(0);
  const [loaded, setLoaded] = useState('');
  const [held, setHeld] = useState(false);
  const [typing, setTyping] = useState(false);
  const [asking, setAsking] = useState(false);
  const [text, setText] = useState('');
  const [progress] = useState(() => new Animated.Value(0));
  const position = useRef(0);
  const story = list[Math.min(index, list.length - 1)];
  const mine = story.user_id === me;
  const liked = story.story_likes.some((l) => l.user_id === me);
  const paused = held || typing || asking || text !== '' || loaded !== story.id;

  function show(next: number) {
    if (next >= list.length) return closeStories();
    position.current = 0;
    progress.setValue(0);
    setIndex(Math.max(0, next));
  }

  useEffect(() => {
    const id = progress.addListener(({ value }) => { position.current = value; });
    return () => progress.removeListener(id);
  }, []);

  useEffect(() => { markSeen(story.id); }, [story.id]);

  // شريط الوقت، بيوقف وأنت كابس أو عم تكتب
  useEffect(() => {
    if (paused) return;
    const run = Animated.timing(progress, { toValue: 1, duration: DURATION * (1 - position.current), easing: Easing.linear, useNativeDriver: false });
    run.start(({ finished }) => { if (finished) show(index + 1); });
    return () => run.stop();
  }, [paused, index, story.id]);

  function confirmDelete() {
    setAsking(true);
    Alert.alert('حذف القصة', 'متأكد؟', [
      { text: 'إلغاء', style: 'cancel', onPress: () => setAsking(false) },
      {
        text: 'حذف', style: 'destructive', onPress: () => {
          position.current = 0;
          progress.setValue(0);
          setAsking(false);
          deleteStory(story);
        },
      },
    ], { cancelable: false });
  }

  async function reply() {
    const body = text.trim();
    if (!body) return soon();
    try {
      await sendMessage(story.user_id, `ردّ على قصتك: ${body}`);
      setText('');
      Alert.alert('تم', 'وصل ردك برسالة خاصة');
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    }
  }

  const person = story.profiles;
  const official = person?.username === 'revo' || person?.username === 'revo_official';

  return (
    <KeyboardAvoidingView behavior="padding" style={[s.screen, { paddingTop: insets.top + 8, paddingBottom: insets.bottom + 8 }]}>
      <View style={s.bars}>
        {list.map((item, i) => (
          <View key={item.id} style={s.track}>
            {i < index && <View style={s.fill} />}
            {i === index && <Animated.View style={[s.fill, { width: progress.interpolate({ inputRange: [0, 1], outputRange: ['0%', '100%'] }) }]} />}
          </View>
        ))}
      </View>

      <View style={s.top}>
        <PersonAvatar url={person?.avatar_url} size={46} />
        <View style={s.names}>
          <View style={s.nameRow}>
            <Text style={s.name} numberOfLines={1}>{person?.name || person?.username || 'مستخدم REVO'}</Text>
            {official && <MaterialCommunityIcons name="check-decagram" size={18} color="#8B4BFF" />}
          </View>
          <Text style={s.time}>{ago(story.created_at)}</Text>
        </View>
        <Pressable onPress={soon} hitSlop={8}><Ionicons name="volume-mute-outline" size={26} color="#FFFFFF" /></Pressable>
        <Pressable onPress={closeStories} hitSlop={10} accessibilityLabel="close"><Ionicons name="close" size={32} color="#FFFFFF" /></Pressable>
      </View>

      <View style={s.stage}>
        <Image key={story.id} source={{ uri: story.image_url }} style={s.image} resizeMode="contain" onLoadEnd={() => setLoaded(story.id)} onLoad={() => setLoaded(story.id)} />
        {loaded !== story.id && <ActivityIndicator color="#8B1CFF" style={s.spinner} />}
        <View style={s.zones}>
          {[-1, 1].map((step) => (
            <Pressable key={step} style={{ flex: 1 }} accessibilityLabel={step > 0 ? 'next' : 'previous'}
              onPress={() => show(index + step)} onLongPress={() => setHeld(true)} onPressOut={() => setHeld(false)} />
          ))}
        </View>
      </View>

      {mine ? (
        <View style={s.bottom}>
          <View style={s.likes}>
            <Ionicons name="heart" size={22} color="#B26BFF" />
            <Text style={s.name}>{story.story_likes.length}</Text>
          </View>
          <Pressable style={s.delete} onPress={confirmDelete} accessibilityLabel="delete story">
            <Ionicons name="trash-outline" size={20} color="#FF6B81" />
            <Text style={s.deleteText}>حذف القصة</Text>
          </Pressable>
        </View>
      ) : (
        <View style={s.bottom}>
          <Pressable onPress={reply} hitSlop={8} accessibilityLabel="send reply">
            <Ionicons name="paper-plane-outline" size={30} color="#FFFFFF" />
          </Pressable>
          <Pressable onPress={() => toggleStoryLike(story)} hitSlop={8} accessibilityLabel="like story">
            <Ionicons name={liked ? 'heart' : 'heart-outline'} size={32} color="#B26BFF" />
          </Pressable>
          <View style={s.pill}>
            <TextInput style={s.input} placeholder="أرسل ردًا..." placeholderTextColor="#A7A3C2" value={text} onChangeText={setText}
              onFocus={() => setTyping(true)} onBlur={() => setTyping(false)} maxLength={1000} onSubmitEditing={reply} returnKeyType="send" />
            <Ionicons name="happy-outline" size={26} color="#A7A3C2" />
          </View>
        </View>
      )}
    </KeyboardAvoidingView>
  );
}

export default function StoryViewer() {
  const { viewing, stories, me } = useStories();
  const list = stories.filter((story) => story.user_id === viewing);

  // إذا انحذفت آخر قصة بيسكر
  useEffect(() => { if (viewing && list.length === 0) closeStories(); }, [viewing, list.length]);

  return (
    <Modal visible={list.length > 0} animationType="fade" onRequestClose={closeStories}>
      {list.length > 0 ? <Player key={viewing} list={list} me={me} /> : null}
    </Modal>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#0A0718' },
  bars: { flexDirection: 'row', gap: 5, paddingHorizontal: 12 },
  track: { flex: 1, height: 3, borderRadius: 2, backgroundColor: '#35305C', overflow: 'hidden' },
  fill: { width: '100%', height: 3, backgroundColor: '#B26BFF' },
  top: { flexDirection: 'row-reverse', alignItems: 'center', gap: 12, paddingHorizontal: 12, paddingVertical: 10 },
  names: { flex: 1, alignItems: 'flex-end' },
  nameRow: { flexDirection: 'row-reverse', alignItems: 'center', gap: 6 },
  name: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
  time: { color: '#A7A3C2', fontSize: 12 },
  stage: { flex: 1, borderRadius: 16, overflow: 'hidden' },
  image: { width: '100%', height: '100%' },
  spinner: { position: 'absolute', alignSelf: 'center', top: '50%' },
  zones: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, flexDirection: 'row' },
  bottom: { flexDirection: 'row', alignItems: 'center', gap: 14, paddingHorizontal: 12, paddingTop: 10 },
  pill: { flex: 1, flexDirection: 'row-reverse', alignItems: 'center', gap: 8, height: 52, borderRadius: 26, borderWidth: 1, borderColor: '#2F2955', backgroundColor: '#15112E', paddingHorizontal: 14 },
  input: { flex: 1, minWidth: 0, color: '#FFFFFF', textAlign: 'right' },
  likes: { flexDirection: 'row', alignItems: 'center', gap: 6, paddingHorizontal: 8 },
  delete: { flex: 1, flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'center', gap: 8, height: 50, borderRadius: 25, borderWidth: 1.5, borderColor: '#FF6B81' },
  deleteText: { color: '#FF6B81', fontSize: 15, fontWeight: '700' },
});
REVO_EOF
git add app/src
git rm -q revo-stories.sh
git commit -qm "stories"
echo "✅ تم التحديث"
