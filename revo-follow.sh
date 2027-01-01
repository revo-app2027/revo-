set -e
test -d app/src || { echo "❌ شغّل الأمر من مجلد revo-"; exit 1; }
cat > app/src/app/_layout.tsx <<'REVO_EOF'
import { Session } from '@supabase/supabase-js';
import { useEffect, useState } from 'react';
import { BackHandler, StyleSheet, View } from 'react-native';
import Comments from '../components/comments';
import Login from '../components/login';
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
      <UserView />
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
import { img } from '../components/icons';
import { confirmRemove, loadPosts, openComments, openNewPost, openUser, Post, toggleLike, toggleRepost, toggleSave, usePosts } from '../components/posts';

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
  overlay: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, alignItems: 'center', justifyContent: 'center' },
  bigHeart: { width: 120, height: 120 },
  icons: { flexDirection: 'row', alignItems: 'center', gap: 18 },
  action: { flexDirection: 'row', alignItems: 'center', gap: 5 },
  caption: { color: C.text, paddingHorizontal: 12, paddingBottom: 14, textAlign: 'right' },
  empty: { margin: 16, minHeight: 220, alignItems: 'center', justifyContent: 'center', gap: 8, borderRadius: 16, borderWidth: 1, borderStyle: 'dashed', borderColor: '#35305C', backgroundColor: C.card },
  camera: { width: 52, height: 52, tintColor: '#B26BFF' },
});
REVO_EOF
cat > app/src/app/profile.tsx <<'REVO_EOF'
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { LinearGradient } from 'expo-linear-gradient';
import { ReactNode, useEffect, useState } from 'react';
import { Alert, Image, ImageSourcePropType, Modal, Pressable, ScrollView, Share, StyleProp, StyleSheet, Text, TextInput, View, ViewStyle } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Avatar from '../components/avatar';
import Header from '../components/header';
import { confirmRemove, openNewPost, Post, toggleRepost, toggleSave, usePosts } from '../components/posts';
import { go } from '../components/tabs-state';
import { img } from '../components/icons';
import { supabase } from '../lib/supabase';


const glow = ['#4FA3FF', '#8B1CFF', '#E04BFF'] as const;
const fields = [['username', 'اسم المستخدم'], ['name', 'الاسم'], ['bio', 'نبذة عنك']] as const;
const sections = [['نشر', img.grid], ['ريلز', img.reels], ['إعادة نشر', img.repost], ['المحفوظات', img.save]] as const;
const emptyText = ['لا توجد منشورات بعد', 'لا توجد ريلز بعد', 'لا يوجد إعادة نشر بعد', 'لا توجد محفوظات بعد'];
const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');
const Pic = ({ uri, size, color }: { uri: string; size: number; color?: string }) => (
  <Image source={{ uri } as ImageSourcePropType} style={{ width: size, height: size, tintColor: color }} />
);
const goHome = () => go('index');

function Ring({ children, style, inner }: { children: ReactNode; style: StyleProp<ViewStyle>; inner: StyleProp<ViewStyle> }) {
  return (
    <LinearGradient colors={glow} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={style}>
      <View style={inner}>{children}</View>
    </LinearGradient>
  );
}

export default function Profile() {
  const [p, setP] = useState({ username: '', name: '', bio: '' });
  const [editing, setEditing] = useState(false);
  const [section, setSection] = useState(0);
  const { posts, me, following, followers } = usePosts();
  const mine = posts.filter((post) => post.user_id === me);
  const [viewing, setViewing] = useState<Post | null>(null);
  const lists = [
    mine,
    [],
    posts.filter((post) => post.reposts.some((row) => row.user_id === me)),
    posts.filter((post) => post.saves.some((row) => row.user_id === me)),
  ];
  const list = lists[section];
  const shown = list.find((post) => post.id === viewing?.id);

  useEffect(() => {
    (async () => {
      const { data: auth } = await supabase.auth.getUser();
      if (!auth.user) return;
      const { data, error } = await supabase.from('profiles').select().eq('id', auth.user.id).maybeSingle();
      if (error) Alert.alert('خطأ', error.message);
      if (data) setP({ username: data.username ?? '', name: data.name ?? '', bio: data.bio ?? '' });
    })();
  }, []);

  async function save() {
    const { data: auth } = await supabase.auth.getUser();
    if (!auth.user) return;
    const { error } = await supabase.from('profiles').upsert({
      id: auth.user.id, name: p.name, bio: p.bio,
      username: p.username.trim().toLowerCase() || null,
    });
    if (error) Alert.alert('خطأ', error.message);
    else setEditing(false);
  }

  const settings = () => Alert.alert('الإعدادات', '', [
    { text: 'إلغاء', style: 'cancel' },
    { text: 'تسجيل الخروج', style: 'destructive', onPress: () => supabase.auth.signOut() },
  ]);

  const official = p.username === 'revo' || p.username === 'revo_official';
  const highlight = (label: string, uri: string) => (
    <Pressable key={label} style={s.center} onPress={soon}>
      <Pic uri={uri} size={54} />
      <Text style={s.storyText}>{label}</Text>
    </Pressable>
  );

  return (
    <SafeAreaView style={s.screen} edges={['top', 'left', 'right']}>
      <Header
        left={<>
          <Pressable onPress={openNewPost} style={s.plusBox} hitSlop={8}>
            <Ionicons name="add" size={22} color="#FFFFFF" />
          </Pressable>
          <Pressable onPress={settings} hitSlop={10}>
            <Ionicons name="ellipsis-horizontal" size={30} color="#FFFFFF" />
          </Pressable>
        </>}
        right={
          <Pressable onPress={goHome} hitSlop={10}>
            <Ionicons name="chevron-forward" size={30} color="#FFFFFF" />
          </Pressable>
        }
      />

      <ScrollView contentContainerStyle={{ paddingBottom: 12 }}>
        <View style={s.header}>
          <Avatar />
          <View style={s.info}>
            <View style={s.nameRow}>
              <Text style={s.name}>{p.name || 'REVO'}</Text>
              {official && <MaterialCommunityIcons name="check-decagram" size={18} color="#2F9BFF" />}
            </View>
            <Text style={s.handle}>@{p.username || 'revo'}</Text>
            <View style={s.counts}>
              {['منشورات', 'متابِعون', 'يتابع'].map((label, i) => (
                <View key={label} style={s.center}>
                  <Text style={s.count}>{[mine.length, followers, following.length][i]}</Text>
                  <Text style={s.muted}>{label}</Text>
                </View>
              ))}
            </View>
          </View>
        </View>

        <Text style={s.bio} numberOfLines={2}>{p.bio || (official ? 'التطبيق الرسمي لـ REVO • تواصل، شارك، استكشف ✨' : 'تواصل، شارك، استكشف ✨')}</Text>

        <View style={s.buttons}>
          <Pressable style={{ flex: 1 }} onPress={editing ? save : () => setEditing(true)}>
            <Ring style={s.border} inner={s.button}>
              <Text style={s.buttonText} numberOfLines={1} adjustsFontSizeToFit>{editing ? 'حفظ' : 'تعديل الملف الشخصي'}</Text>
            </Ring>
          </Pressable>
          <Pressable style={{ flex: 1 }} onPress={() => Share.share({ message: 'تابعني على REVO: @' + p.username })}>
            <Ring style={s.border} inner={s.button}>
              <Text style={s.buttonText} numberOfLines={1} adjustsFontSizeToFit>مشاركة الملف</Text>
            </Ring>
          </Pressable>
        </View>

        {editing && fields.map(([key, label]) => (
          <TextInput key={key} style={s.input} placeholder={label} placeholderTextColor="#A7A3C2"
            autoCapitalize="none" value={p[key]} onChangeText={(v) => setP({ ...p, [key]: v })} />
        ))}

        <View style={s.stories}>
          <Pressable style={s.center} onPress={soon}>
            <View style={s.newStory}>
              <Ionicons name="add" size={24} color="#FFFFFF" />
            </View>
            <Text style={s.storyText}>أضف جديد</Text>
          </Pressable>
          {highlight('مميز', img.hCrown)}
          {highlight('أصدقاء', img.hPalm)}
          {highlight('متابعة', img.hHeart)}
          {highlight('REVO', img.hRevo)}
        </View>

        <View style={s.sections}>
          <View style={s.line} />
          {sections.map(([label, uri], i) => (
            <Pressable key={label} style={s.section} onPress={() => setSection(i)}>
              <Pic uri={uri} size={22} color={i === section ? '#B26BFF' : '#A7A3C2'} />
              <Text style={[s.muted, s.sectionText, i === section && { color: '#FFFFFF' }]}>{label}</Text>
              <View style={[s.underline, i === section && s.underlineOn]} />
            </Pressable>
          ))}
        </View>

        {list.length > 0 ? (
          <View style={s.grid}>
            {list.map((post) => (
              <Pressable key={post.id} style={s.cell} onPress={() => setViewing(post)}>
                <Image source={{ uri: post.image_url }} style={s.thumb} />
              </Pressable>
            ))}
          </View>
        ) : (
          <Pressable style={s.empty} onPress={section === 0 ? openNewPost : soon}>
            <Pic uri={img.camera} size={52} color="#B26BFF" />
            <Text style={s.emptyTitle}>{emptyText[section]}</Text>
            {section === 0 && <Text style={s.muted}>انقر على + لنشر أول صورة</Text>}
          </Pressable>
        )}
      </ScrollView>

      <Modal visible={!!shown} transparent animationType="fade" onRequestClose={() => setViewing(null)}>
        {shown && (
          <View style={s.viewer}>
            <Pressable style={s.close} onPress={() => setViewing(null)} hitSlop={12}>
              <Ionicons name="close" size={30} color="#FFFFFF" />
            </Pressable>
            <Image source={{ uri: shown.image_url }} style={s.big} />
            {shown.caption ? <Text style={s.viewerText}>{shown.caption}</Text> : null}
            <Pressable style={s.delete} onPress={() => (section === 2 ? toggleRepost(shown) : section === 3 ? toggleSave(shown) : confirmRemove(shown))}>
              <Ionicons name="trash-outline" size={20} color="#FF6B81" />
              <Text style={s.deleteText}>{section === 2 ? 'إلغاء إعادة النشر' : section === 3 ? 'إزالة من المحفوظات' : 'حذف المنشور'}</Text>
            </Pressable>
          </View>
        )}
      </Modal>
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A' },
  center: { alignItems: 'center' },
  plusBox: { borderWidth: 2, borderColor: '#FFFFFF', borderRadius: 8, padding: 2 },
  header: { flexDirection: 'row-reverse', alignItems: 'center', gap: 14, paddingHorizontal: 16, paddingTop: 14 },
  info: { flex: 1, alignItems: 'flex-end' },
  nameRow: { flexDirection: 'row-reverse', alignItems: 'center', gap: 6 },
  name: { color: '#FFFFFF', fontSize: 19, fontWeight: '800' },
  handle: { color: '#A7A3C2', fontSize: 13 },
  counts: { flexDirection: 'row-reverse', gap: 22 },
  count: { color: '#FFFFFF', fontSize: 17, fontWeight: '800' },
  muted: { color: '#A7A3C2', fontSize: 12 },
  bio: { color: '#FFFFFF', fontSize: 12.5, textAlign: 'right', paddingHorizontal: 16, paddingVertical: 10 },
  buttons: { flexDirection: 'row-reverse', gap: 8, paddingHorizontal: 16 },
  border: { borderRadius: 13, padding: 1.5, boxShadow: '0 0 10px #8B1CFF77' },
  button: { height: 46, borderRadius: 12, paddingHorizontal: 10, backgroundColor: '#0D0A24', alignItems: 'center', justifyContent: 'center' },
  buttonText: { color: '#FFFFFF', fontSize: 12, fontWeight: '600' },
  input: { marginHorizontal: 16, marginTop: 10, backgroundColor: '#0D0A24', color: '#FFFFFF', borderRadius: 14, borderWidth: 1, borderColor: '#2F6BFF', paddingHorizontal: 14, paddingVertical: 10, textAlign: 'right' },
  stories: { flexDirection: 'row-reverse', justifyContent: 'space-around', paddingVertical: 12, paddingHorizontal: 8, borderBottomWidth: 1, borderColor: '#1C1838' },
  newStory: { width: 54, height: 54, borderRadius: 27, borderWidth: 2, borderColor: '#35305C', backgroundColor: '#0D0A24', alignItems: 'center', justifyContent: 'center' },
  storyText: { color: '#FFFFFF', fontSize: 10 },
  sections: { flexDirection: 'row-reverse' },
  section: { flex: 1, alignItems: 'center', paddingTop: 8 },
  sectionText: { fontSize: 10 },
  line: { position: 'absolute', left: 0, right: 0, bottom: 1, height: 1, backgroundColor: '#3A3564' },
  underline: { height: 3, alignSelf: 'stretch', marginTop: 4, borderRadius: 2 },
  underlineOn: { backgroundColor: '#B26BFF', boxShadow: '0 0 8px #B26BFF' },
  empty: { margin: 16, minHeight: 190, alignItems: 'center', justifyContent: 'center', gap: 6, borderRadius: 16, borderWidth: 1, borderStyle: 'dashed', borderColor: '#35305C', backgroundColor: '#0D0A24' },
  grid: { flexDirection: 'row-reverse', flexWrap: 'wrap', paddingTop: 2 },
  cell: { width: '33.33%', aspectRatio: 1, padding: 1 },
  thumb: { width: '100%', height: '100%' },
  viewer: { flex: 1, backgroundColor: 'rgba(5, 3, 26, 0.97)', justifyContent: 'center', padding: 20, gap: 16 },
  close: { position: 'absolute', top: 48, left: 20 },
  big: { width: '100%', aspectRatio: 1, borderRadius: 18 },
  viewerText: { color: '#FFFFFF', fontSize: 14, textAlign: 'right' },
  delete: { flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'center', gap: 8, height: 50, borderRadius: 14, borderWidth: 1.5, borderColor: '#FF6B81' },
  deleteText: { color: '#FF6B81', fontSize: 15, fontWeight: '600' },
  emptyTitle: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
});
REVO_EOF
cat > app/src/app/search.tsx <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { useEffect, useState } from 'react';
import { Alert, Image, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Header from '../components/header';
import { openUser, toggleFollow, usePosts } from '../components/posts';
import { useTab } from '../components/tabs-state';
import { supabase } from '../lib/supabase';

type User = { id: string; username: string; name: string | null; avatar_url: string | null };

export default function Search() {
  const [query, setQuery] = useState('');
  const [users, setUsers] = useState<User[]>([]);
  const { me, following } = usePosts();
  const tab = useTab();

  useEffect(() => {
    if (tab !== 'search' || !me) return;
    let current = true;
    const timer = setTimeout(async () => {
      const text = query.replace(/[^\p{L}\p{N}_. ]/gu, '').trim();
      let request = supabase.from('profiles').select('id, username, name, avatar_url').not('username', 'is', null).neq('id', me);
      if (text) request = request.or(`username.ilike.%${text}%,name.ilike.%${text}%`);
      const { data, error } = await request.order('username').limit(30);
      if (!current) return;
      if (error) Alert.alert('خطأ', error.message);
      else setUsers(data as User[]);
    }, 300);
    return () => { current = false; clearTimeout(timer); };
  }, [query, tab, me]);

  return (
    <SafeAreaView style={s.screen} edges={['top', 'left', 'right']}>
      <Header />
      <View style={s.box}>
        <Ionicons name="search" size={20} color="#A7A3C2" />
        <TextInput style={s.input} placeholder="ابحث عن شخص..." placeholderTextColor="#A7A3C2" autoCapitalize="none" value={query} onChangeText={setQuery} />
      </View>
      <ScrollView keyboardShouldPersistTaps="handled">
        {users.length === 0 && <Text style={s.none}>ما في نتائج</Text>}
        {users.map((user) => {
          const on = following.includes(user.id);
          return (
            <Pressable key={user.id} style={s.row} onPress={() => openUser(user.id)}>
              {user.avatar_url
                ? <Image source={{ uri: user.avatar_url }} style={s.avatar} />
                : <View style={s.avatar}><Ionicons name="person" size={22} color="#A7A3C2" /></View>}
              <View style={s.names}>
                <Text style={s.username}>{user.username}</Text>
                {user.name ? <Text style={s.name}>{user.name}</Text> : null}
              </View>
              <Pressable style={[s.follow, on && s.followed]} onPress={() => toggleFollow(user.id)}>
                <Text style={s.followText}>{on ? 'إلغاء المتابعة' : 'متابعة'}</Text>
              </Pressable>
            </Pressable>
          );
        })}
      </ScrollView>
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A' },
  box: { flexDirection: 'row-reverse', alignItems: 'center', gap: 8, margin: 12, paddingHorizontal: 14, height: 46, borderRadius: 23, borderWidth: 1, borderColor: '#2F6BFF', backgroundColor: '#0D0A24' },
  input: { flex: 1, color: '#FFFFFF', textAlign: 'right' },
  none: { color: '#A7A3C2', textAlign: 'center', marginTop: 30 },
  row: { flexDirection: 'row-reverse', alignItems: 'center', gap: 12, paddingHorizontal: 14, paddingVertical: 9 },
  avatar: { width: 48, height: 48, borderRadius: 24, borderWidth: 1.5, borderColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
  names: { flex: 1, alignItems: 'flex-end' },
  username: { color: '#FFFFFF', fontSize: 15, fontWeight: '700' },
  name: { color: '#A7A3C2', fontSize: 12 },
  follow: { minWidth: 92, height: 34, paddingHorizontal: 12, borderRadius: 10, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
  followed: { backgroundColor: '#0D0A24', borderWidth: 1, borderColor: '#35305C' },
  followText: { color: '#FFFFFF', fontSize: 12, fontWeight: '600' },
});
REVO_EOF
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
    if (error) throw error;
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
    if (error) throw error;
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
cat > app/src/components/big-heart.ts <<'REVO_EOF'
export const bigHeart = 'data:image/png;base64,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';
REVO_EOF
cat > app/src/components/user-view.tsx <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { useEffect, useState } from 'react';
import { ActivityIndicator, Alert, Image, Modal, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { supabase } from '../lib/supabase';
import { closeUser, toggleFollow, usePosts } from './posts';

type Info = {
  username: string | null; name: string | null; bio: string | null; avatar_url: string | null;
  followers: number; following: number;
  posts: { id: string; image_url: string; caption: string | null }[];
};

function Page({ id }: { id: string }) {
  const [info, setInfo] = useState<Info | null>(null);
  const [photo, setPhoto] = useState<Info['posts'][number] | null>(null);
  const { following } = usePosts();
  const insets = useSafeAreaInsets();
  const on = following.includes(id);
  // هل كنت متابعه وقت تحميل الصفحة، لحتى يضل العدد صحيح
  const [before, setBefore] = useState(on);

  useEffect(() => {
    (async () => {
      const count = (column: string) => supabase.from('follows').select('*', { count: 'exact', head: true }).eq(column, id);
      const [profile, fans, follows, posts] = await Promise.all([
        supabase.from('profiles').select('username, name, bio, avatar_url').eq('id', id).maybeSingle(),
        count('following_id'),
        count('follower_id'),
        supabase.from('posts').select('id, image_url, caption').eq('user_id', id).order('created_at', { ascending: false }).limit(60),
      ]);
      const error = profile.error || fans.error || follows.error || posts.error;
      if (error) Alert.alert('خطأ', error.message);
      setBefore(on);
      setInfo({
        username: null, name: null, bio: null, avatar_url: null, ...profile.data,
        followers: fans.count ?? 0, following: follows.count ?? 0, posts: posts.data ?? [],
      });
    })();
  }, []);

  if (!info) return <View style={s.screen}><ActivityIndicator color="#8B1CFF" style={{ marginTop: 120 }} /></View>;

  const followers = Math.max(0, info.followers + Number(on) - Number(before));
  const counts = [[info.posts.length, 'منشورات'], [followers, 'متابِعون'], [info.following, 'يتابع']] as const;

  return (
    <View style={[s.screen, { paddingTop: insets.top }]}>
      <View style={s.top}>
        <Pressable onPress={closeUser} hitSlop={12} accessibilityLabel="back">
          <Ionicons name="chevron-forward" size={30} color="#FFFFFF" />
        </Pressable>
        <Text style={s.title}>{info.username || 'مستخدم REVO'}</Text>
        <View style={{ width: 30 }} />
      </View>
      <ScrollView>
        <View style={s.header}>
          {info.avatar_url
            ? <Image source={{ uri: info.avatar_url }} style={s.avatar} />
            : <View style={s.avatar}><Ionicons name="person" size={40} color="#A7A3C2" /></View>}
          <View style={s.counts}>
            {counts.map(([n, label]) => (
              <View key={label} style={{ alignItems: 'center' }}>
                <Text style={s.count}>{n}</Text>
                <Text style={s.muted}>{label}</Text>
              </View>
            ))}
          </View>
        </View>
        {info.name ? <Text style={s.name}>{info.name}</Text> : null}
        {info.bio ? <Text style={s.bio}>{info.bio}</Text> : null}
        <Pressable style={[s.follow, on && s.followed]} onPress={() => toggleFollow(id)}>
          <Text style={s.followText}>{on ? 'إلغاء المتابعة' : 'متابعة'}</Text>
        </Pressable>
        <View style={s.grid}>
          {info.posts.map((post) => (
            <Pressable key={post.id} style={s.cell} onPress={() => setPhoto(post)}>
              <Image source={{ uri: post.image_url }} style={s.thumb} />
            </Pressable>
          ))}
        </View>
        {info.posts.length === 0 && <Text style={[s.muted, { textAlign: 'center', marginTop: 30 }]}>لا توجد منشورات بعد</Text>}
      </ScrollView>
      {photo && (
        <Pressable style={s.viewer} onPress={() => setPhoto(null)}>
          <Image source={{ uri: photo.image_url }} style={s.big} />
          {photo.caption ? <Text style={s.bio}>{photo.caption}</Text> : null}
        </Pressable>
      )}
    </View>
  );
}

export default function UserView() {
  const { visiting } = usePosts();
  return (
    <Modal visible={!!visiting} animationType="slide" onRequestClose={closeUser}>
      {visiting ? <Page key={visiting} id={visiting} /> : null}
    </Modal>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A' },
  top: { flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 12, height: 56 },
  title: { color: '#FFFFFF', fontSize: 17, fontWeight: '800' },
  header: { flexDirection: 'row-reverse', alignItems: 'center', gap: 16, paddingHorizontal: 16, paddingVertical: 10 },
  avatar: { width: 86, height: 86, borderRadius: 43, borderWidth: 2, borderColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
  counts: { flex: 1, flexDirection: 'row-reverse', justifyContent: 'space-around' },
  count: { color: '#FFFFFF', fontSize: 17, fontWeight: '800' },
  muted: { color: '#A7A3C2', fontSize: 12 },
  name: { color: '#FFFFFF', fontWeight: '700', textAlign: 'right', paddingHorizontal: 16 },
  bio: { color: '#FFFFFF', fontSize: 13, textAlign: 'right', paddingHorizontal: 16 },
  follow: { margin: 16, height: 44, borderRadius: 12, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
  followed: { backgroundColor: '#0D0A24', borderWidth: 1, borderColor: '#35305C' },
  followText: { color: '#FFFFFF', fontWeight: '700' },
  grid: { flexDirection: 'row-reverse', flexWrap: 'wrap' },
  cell: { width: '33.33%', aspectRatio: 1, padding: 1 },
  thumb: { width: '100%', height: '100%' },
  viewer: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, backgroundColor: 'rgba(5, 3, 26, 0.97)', justifyContent: 'center', gap: 14 },
  big: { width: '100%', aspectRatio: 1 },
});
REVO_EOF
git add app/src
git rm -q revo-follow.sh
git commit -qm "heart animation, save, repost, search, follow"
echo "✅ تم التحديث"
