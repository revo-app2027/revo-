set -e
test -d app/src || { echo "❌ شغّل الأمر من مجلد revo-"; exit 1; }
cat > app/src/components/posts.ts <<'REVO_EOF'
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
REVO_EOF
cat > app/src/components/comments.tsx <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { useEffect, useState } from 'react';
import { ActivityIndicator, Alert, Image, KeyboardAvoidingView, Modal, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { supabase } from '../lib/supabase';
import { closeComments, setCommentCount, usePosts } from './posts';

type Comment = {
  id: string;
  user_id: string;
  body: string;
  profiles: { username: string | null; avatar_url: string | null } | null;
};

const columns = 'id, user_id, body, profiles!comments_user_id_fkey(username, avatar_url)';

function Sheet({ postId }: { postId: string }) {
  const { posts, me } = usePosts();
  const insets = useSafeAreaInsets();
  const [list, setList] = useState<Comment[]>([]);
  const [loading, setLoading] = useState(true);
  const [text, setText] = useState('');
  const [sending, setSending] = useState(false);
  const owner = posts.find((p) => p.id === postId)?.user_id === me;

  function show(next: Comment[]) {
    setList(next);
    setCommentCount(postId, next.length);
  }

  async function load() {
    const { data, error } = await supabase.from('comments').select(columns).eq('post_id', postId).order('created_at').limit(200);
    setLoading(false);
    if (error) return Alert.alert('خطأ', error.message);
    show(data as unknown as Comment[]);
  }

  useEffect(() => { load(); }, []);

  async function send() {
    const body = text.trim();
    if (!body || sending) return;
    setSending(true);
    try {
      const profile = await supabase.from('profiles').upsert({ id: me });
      if (profile.error) throw profile.error;
      const { error } = await supabase.from('comments').insert({ post_id: postId, body });
      if (error) throw error;
      setText('');
      await load();
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    } finally {
      setSending(false);
    }
  }

  const remove = (id: string) => Alert.alert('حذف التعليق', 'متأكد؟', [
    { text: 'إلغاء', style: 'cancel' },
    {
      text: 'حذف', style: 'destructive', onPress: async () => {
        const { error } = await supabase.from('comments').delete().eq('id', id);
        if (error) return Alert.alert('خطأ', error.message);
        show(list.filter((c) => c.id !== id));
      },
    },
  ]);

  return (
    <KeyboardAvoidingView behavior="padding" style={s.back}>
      <Pressable style={s.outside} onPress={closeComments} accessibilityLabel="close" />
      <View style={[s.sheet, { paddingBottom: insets.bottom + 8 }]}>
        <View style={s.grip} />
        <Text style={s.title}>التعليقات</Text>
        <ScrollView style={{ flex: 1 }} contentContainerStyle={s.list} keyboardShouldPersistTaps="handled">
          {loading && <ActivityIndicator color="#8B1CFF" />}
          {!loading && list.length === 0 && <Text style={s.none}>ما في تعليقات بعد، كون أول واحد 💜</Text>}
          {list.map((c) => (
            <View key={c.id} style={s.item}>
              {c.profiles?.avatar_url
                ? <Image source={{ uri: c.profiles.avatar_url }} style={s.avatar} />
                : <View style={s.avatar}><Ionicons name="person" size={16} color="#A7A3C2" /></View>}
              <View style={{ flex: 1 }}>
                <Text style={s.name}>{c.profiles?.username || 'مستخدم REVO'}</Text>
                <Text style={s.body}>{c.body}</Text>
              </View>
              {(c.user_id === me || owner) && (
                <Pressable onPress={() => remove(c.id)} hitSlop={10}>
                  <Ionicons name="trash-outline" size={18} color="#A7A3C2" />
                </Pressable>
              )}
            </View>
          ))}
        </ScrollView>
        <View style={s.bar}>
          <Pressable style={[s.send, !text.trim() && { opacity: 0.5 }]} onPress={send} disabled={sending} accessibilityLabel="send">
            {sending ? <ActivityIndicator color="#FFFFFF" /> : <Ionicons name="arrow-up" size={22} color="#FFFFFF" />}
          </Pressable>
          <TextInput style={s.input} placeholder="اكتب تعليق..." placeholderTextColor="#A7A3C2" value={text} onChangeText={setText} maxLength={500} multiline />
        </View>
      </View>
    </KeyboardAvoidingView>
  );
}

export default function Comments() {
  const { commenting } = usePosts();
  return (
    <Modal visible={!!commenting} transparent animationType="slide" onRequestClose={closeComments}>
      {commenting ? <Sheet key={commenting} postId={commenting} /> : null}
    </Modal>
  );
}

const s = StyleSheet.create({
  back: { flex: 1, backgroundColor: 'rgba(0, 0, 0, 0.5)' },
  outside: { flex: 1 },
  sheet: { height: '70%', backgroundColor: '#0D0A24', borderTopLeftRadius: 24, borderTopRightRadius: 24, borderTopWidth: 1.5, borderColor: '#8B1CFF' },
  grip: { alignSelf: 'center', width: 40, height: 4, borderRadius: 2, backgroundColor: '#35305C', marginTop: 10 },
  title: { color: '#FFFFFF', fontSize: 16, fontWeight: '800', textAlign: 'center', paddingVertical: 10 },
  list: { padding: 16, gap: 16 },
  none: { color: '#A7A3C2', textAlign: 'center', marginTop: 20 },
  item: { flexDirection: 'row-reverse', alignItems: 'flex-start', gap: 10 },
  avatar: { width: 34, height: 34, borderRadius: 17, borderWidth: 1.5, borderColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
  name: { color: '#FFFFFF', fontSize: 13, fontWeight: '700', textAlign: 'right' },
  body: { color: '#E4E2F2', fontSize: 14, textAlign: 'right' },
  bar: { flexDirection: 'row', alignItems: 'flex-end', gap: 8, paddingHorizontal: 12, paddingTop: 8 },
  input: { flex: 1, maxHeight: 100, minHeight: 44, borderRadius: 22, borderWidth: 1, borderColor: '#2F6BFF', color: '#FFFFFF', paddingHorizontal: 16, textAlign: 'right' },
  send: { width: 44, height: 44, borderRadius: 22, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
});
REVO_EOF
cat > app/src/app/_layout.tsx <<'REVO_EOF'
import { Session } from '@supabase/supabase-js';
import { useEffect, useState } from 'react';
import { BackHandler, StyleSheet, View } from 'react-native';
import Comments from '../components/comments';
import Login from '../components/login';
import NewPost from '../components/new-post';
import { clearPosts } from '../components/posts';
import TabBar from '../components/tab-bar';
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
      if (event === 'SIGNED_OUT') { go('index'); clearPosts(); }
      setSession(value);
    });
    return () => data.subscription.unsubscribe();
  }, []);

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
import { useEffect, useRef } from 'react';
import { Alert, Image, Pressable, RefreshControl, ScrollView, StyleSheet, Text, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Header from '../components/header';
import { img } from '../components/icons';
import { confirmRemove, loadPosts, openComments, openNewPost, Post, toggleLike, usePosts } from '../components/posts';

const C = { bg: '#05031A', card: '#0D0A24', purple: '#8B1CFF', text: '#FFFFFF', muted: '#A7A3C2' };

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');

// من اليسار إلى اليمين
const stories = [['مميز', img.hCrown], ['أصدقاء', img.hPalm], ['متابعة', img.hHeart], ['REVO', img.hRevo]] as const;

function Card({ post, me }: { post: Post; me: string }) {
  const name = post.profiles?.username || 'مستخدم REVO';
  const mine = post.user_id === me;
  const liked = post.likes.some((l) => l.user_id === me);
  const count = post.comments[0]?.count ?? 0;
  const lastTap = useRef(0);

  // كبستين على الصورة = لايك
  function tapPhoto() {
    const now = Date.now();
    if (now - lastTap.current < 300 && !liked) toggleLike(post);
    lastTap.current = now;
  }
  return (
    <View style={s.card}>
      <View style={s.row}>
        <View style={s.author}>
          {post.profiles?.avatar_url
            ? <Image source={{ uri: post.profiles.avatar_url }} style={s.avatar} />
            : <View style={s.avatar}><Ionicons name="person" size={18} color={C.muted} /></View>}
          <Text style={s.bold}>{name}</Text>
        </View>
        {mine && (
          <Pressable onPress={() => confirmRemove(post)} hitSlop={12}>
            <Ionicons name="ellipsis-vertical" size={20} color={C.text} />
          </Pressable>
        )}
      </View>
      <Pressable onPress={tapPhoto}>
        <Image source={{ uri: post.image_url }} style={s.photo} />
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
          <Pressable onPress={soon} hitSlop={8}><Ionicons name="repeat" size={26} color={C.text} /></Pressable>
        </View>
        <Pressable onPress={soon} hitSlop={8}><Ionicons name="bookmark-outline" size={24} color={C.text} /></Pressable>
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
        <View style={s.stories}>
          <Pressable style={s.center} onPress={soon}>
            <View style={s.newStory}><Ionicons name="add" size={24} color={C.text} /></View>
            <Text style={s.small}>قصتك</Text>
          </Pressable>
          {stories.map(([name, uri]) => (
            <Pressable key={name} style={s.center} onPress={soon}>
              <Image source={{ uri }} style={s.story} />
              <Text style={s.small}>{name}</Text>
            </Pressable>
          ))}
        </View>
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
  stories: { flexDirection: 'row-reverse', justifyContent: 'space-around', paddingVertical: 10 },
  center: { alignItems: 'center', gap: 4 },
  story: { width: 58, height: 58 },
  newStory: { width: 58, height: 58, borderRadius: 29, borderWidth: 2, borderColor: '#35305C', backgroundColor: C.card, alignItems: 'center', justifyContent: 'center' },
  small: { color: C.text, fontSize: 11 },
  card: { marginBottom: 10 },
  row: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', padding: 12 },
  author: { flexDirection: 'row', alignItems: 'center', gap: 10 },
  avatar: { width: 34, height: 34, borderRadius: 17, borderWidth: 1.5, borderColor: C.purple, alignItems: 'center', justifyContent: 'center' },
  bold: { color: C.text, fontWeight: '700' },
  photo: { width: '100%', aspectRatio: 1 },
  icons: { flexDirection: 'row', alignItems: 'center', gap: 18 },
  action: { flexDirection: 'row', alignItems: 'center', gap: 5 },
  caption: { color: C.text, paddingHorizontal: 12, paddingBottom: 14, textAlign: 'right' },
  empty: { margin: 16, minHeight: 220, alignItems: 'center', justifyContent: 'center', gap: 8, borderRadius: 16, borderWidth: 1, borderStyle: 'dashed', borderColor: '#35305C', backgroundColor: C.card },
  camera: { width: 52, height: 52, tintColor: '#B26BFF' },
});
REVO_EOF
git add app/src
git rm -q revo-likes.sh
git commit -qm "likes, comments, frameless feed"
echo "✅ تم التحديث"
