set -e
test -d app/src || { echo "❌ شغّل الأمر من مجلد revo-"; exit 1; }
echo "⏳ عم نزل أداة تعديل الصور..."
(cd app && npm install --save-exact @shopify/react-native-skia@2.14.0)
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
import PhotoEditor from '../components/photo-editor';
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
      <PhotoEditor />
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
import { ratio } from '../components/ratio';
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
        <Image source={{ uri: post.image_url }} style={[s.photo, { aspectRatio: ratio(post.image_url) }]} />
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
cat > app/src/app/profile.tsx <<'REVO_EOF'
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { LinearGradient } from 'expo-linear-gradient';
import { ReactNode, useEffect, useState } from 'react';
import { Alert, Image, ImageSourcePropType, Modal, Pressable, ScrollView, Share, StyleProp, StyleSheet, Text, TextInput, View, ViewStyle } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Avatar from '../components/avatar';
import Header from '../components/header';
import { confirmRemove, openNewPost, Post, toggleRepost, toggleSave, usePosts } from '../components/posts';
import { ratio } from '../components/ratio';
import { go, useTab } from '../components/tabs-state';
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
  const tab = useTab();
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
    if (editing) return;
    (async () => {
      const { data: auth } = await supabase.auth.getUser();
      if (!auth.user) return;
      const { data, error } = await supabase.from('profiles').select().eq('id', auth.user.id).maybeSingle();
      if (error) Alert.alert('خطأ', error.message);
      if (data) setP({ username: data.username ?? '', name: data.name ?? '', bio: data.bio ?? '' });
    })();
  }, [tab]);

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
            <Image source={{ uri: shown.image_url }} style={[s.big, { aspectRatio: ratio(shown.image_url) }]} />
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
  big: { width: '100%', maxHeight: '65%', borderRadius: 18 },
  viewerText: { color: '#FFFFFF', fontSize: 14, textAlign: 'right' },
  delete: { flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'center', gap: 8, height: 50, borderRadius: 14, borderWidth: 1.5, borderColor: '#FF6B81' },
  deleteText: { color: '#FF6B81', fontSize: 15, fontWeight: '600' },
  emptyTitle: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
});
REVO_EOF
cat > app/src/components/new-post.tsx <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import * as ImagePicker from 'expo-image-picker';
import { editImage, Edited } from './edit-store';
import { useState } from 'react';
import { ActivityIndicator, Alert, Image, KeyboardAvoidingView, Modal, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { closeNewPost, publish, usePosts } from './posts';
import { go } from './tabs-state';

export default function NewPost() {
  const { composing } = usePosts();
  const [image, setImage] = useState<Edited | null>(null);
  const [caption, setCaption] = useState('');
  const [busy, setBusy] = useState(false);

  function close() {
    if (busy) return;
    setImage(null);
    setCaption('');
    closeNewPost();
  }

  async function pick() {
    const result = await ImagePicker.launchImageLibraryAsync({ mediaTypes: ['images'], quality: 0.9, base64: true });
    if (result.canceled) return;
    const edited = await editImage(result.assets[0].base64!, false);
    if (edited) setImage(edited);
  }

  async function send() {
    if (!image) return Alert.alert('', 'اختار صورة أولاً');
    setBusy(true);
    try {
      await publish(image, caption);
      setImage(null);
      setCaption('');
      closeNewPost();
      go('index');
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    } finally {
      setBusy(false);
    }
  }

  return (
    <Modal visible={composing} animationType="slide" onRequestClose={close}>
      <SafeAreaView style={s.screen}>
        <View style={s.bar}>
          <Pressable onPress={close} hitSlop={12} accessibilityLabel="close">
            <Ionicons name="close" size={30} color="#FFFFFF" />
          </Pressable>
          <Text style={s.title}>منشور جديد</Text>
          <View style={{ width: 30 }} />
        </View>
        <KeyboardAvoidingView behavior="padding" style={{ flex: 1 }}>
          <ScrollView contentContainerStyle={s.content} keyboardShouldPersistTaps="handled">
            <Pressable style={[s.box, image && { aspectRatio: image.width / image.height, maxHeight: 420, width: undefined, alignSelf: 'center', height: Math.min(420, 340 * image.height / image.width) }]} onPress={pick}>
              {image
                ? <Image source={{ uri: `data:image/jpeg;base64,${image.base64}` }} style={s.image} />
                : <>
                    <Ionicons name="images-outline" size={52} color="#B26BFF" />
                    <Text style={s.hint}>اضغط لتختار صورة</Text>
                  </>}
            </Pressable>
            <TextInput style={s.input} placeholder="اكتب وصف..." placeholderTextColor="#A7A3C2" multiline maxLength={500} value={caption} onChangeText={setCaption} />
            <Pressable style={[s.button, (!image || busy) && s.off]} onPress={send} disabled={busy}>
              {busy ? <ActivityIndicator color="#FFFFFF" /> : <Text style={s.buttonText}>نشر</Text>}
            </Pressable>
          </ScrollView>
        </KeyboardAvoidingView>
      </SafeAreaView>
    </Modal>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A' },
  bar: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 16, height: 58, borderBottomWidth: 1, borderColor: '#1C1838' },
  title: { color: '#FFFFFF', fontSize: 18, fontWeight: '800' },
  content: { padding: 16, gap: 14 },
  box: { width: '100%', aspectRatio: 1, borderRadius: 18, borderWidth: 1, borderStyle: 'dashed', borderColor: '#35305C', backgroundColor: '#0D0A24', alignItems: 'center', justifyContent: 'center', gap: 10, overflow: 'hidden' },
  image: { width: '100%', height: '100%' },
  hint: { color: '#A7A3C2', fontSize: 14 },
  input: { minHeight: 80, backgroundColor: '#0D0A24', color: '#FFFFFF', borderRadius: 14, borderWidth: 1, borderColor: '#2F6BFF', padding: 14, textAlign: 'right', textAlignVertical: 'top' },
  button: { height: 50, borderRadius: 14, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
  off: { opacity: 0.5 },
  buttonText: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
});
REVO_EOF
cat > app/src/components/posts.ts <<'REVO_EOF'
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
REVO_EOF
cat > app/src/components/stories.ts <<'REVO_EOF'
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
cat > app/src/components/user-view.tsx <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { useEffect, useState } from 'react';
import { ActivityIndicator, Alert, Image, Modal, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { supabase } from '../lib/supabase';
import { openChat } from './chats';
import { ratio } from './ratio';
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
        <View style={s.buttons}>
          <Pressable style={[s.follow, on && s.followed]} onPress={() => toggleFollow(id)}>
            <Text style={s.followText}>{on ? 'إلغاء المتابعة' : 'متابعة'}</Text>
          </Pressable>
          <Pressable style={[s.follow, s.followed]} onPress={() => { closeUser(); openChat(id); }}>
            <Text style={s.followText}>مراسلة</Text>
          </Pressable>
        </View>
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
          <Image source={{ uri: photo.image_url }} style={[s.big, { aspectRatio: ratio(photo.image_url) }]} />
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
  buttons: { flexDirection: 'row-reverse', gap: 10, margin: 16 },
  follow: { flex: 1, height: 44, borderRadius: 12, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
  followed: { backgroundColor: '#0D0A24', borderWidth: 1, borderColor: '#35305C' },
  followText: { color: '#FFFFFF', fontWeight: '700' },
  grid: { flexDirection: 'row-reverse', flexWrap: 'wrap' },
  cell: { width: '33.33%', aspectRatio: 1, padding: 1 },
  thumb: { width: '100%', height: '100%' },
  viewer: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, backgroundColor: 'rgba(5, 3, 26, 0.97)', justifyContent: 'center', gap: 14 },
  big: { width: '100%', maxHeight: '75%' },
});
REVO_EOF
cat > app/src/components/compose.ts <<'REVO_EOF'
// الرسم نفسه للمعاينة وللصورة النهائية، لحتى يطلعو متل بعض بالضبط
import { SkCanvas, SkImage, Skia, TextAlign, TextDirection } from '@shopify/react-native-skia';

export type Item = { id: number; text: string; color: string; size: number; x: number; y: number }; // القياسات نسبة من الإطار
export type Stroke = { color: string; points: [number, number][] };
export type Scene = {
  image: SkImage;
  contain: boolean;
  zoom: number;
  panX: number;
  panY: number;
  matrix: number[];
  strokes: Stroke[];
  items: Item[];
  caption: string;
};

export const BACK = '#120B24';

export function place(scene: Scene, W: number, H: number) {
  const iw = scene.image.width();
  const ih = scene.image.height();
  const fit = scene.contain ? Math.min(W / iw, H / ih) : Math.max(W / iw, H / ih);
  const width = iw * fit * scene.zoom;
  const height = ih * fit * scene.zoom;
  const limitX = Math.abs(width - W) / 2 / W;
  const limitY = Math.abs(height - H) / 2 / H;
  const panX = Math.min(limitX, Math.max(-limitX, scene.panX));
  const panY = Math.min(limitY, Math.max(-limitY, scene.panY));
  return { x: (W - width) / 2 + panX * W, y: (H - height) / 2 + panY * H, width, height, scale: fit * scene.zoom, panX, panY };
}

export function paragraph(text: string, color: string, size: number, maxWidth: number) {
  const p = Skia.ParagraphBuilder.Make({
    textAlign: TextAlign.Center,
    textDirection: /[\u0600-\u06FF]/.test(text) ? TextDirection.RTL : TextDirection.LTR,
  })
    .pushStyle({
      color: Skia.Color(color),
      fontSize: size,
      shadows: [{ color: Skia.Color('rgba(0,0,0,0.6)'), blurRadius: size / 6, offset: { x: 0, y: size / 20 } }],
    })
    .addText(text)
    .pop()
    .build();
  p.layout(maxWidth);
  return p;
}

export function drawScene(canvas: SkCanvas, scene: Scene, W: number, H: number) {
  const back = Skia.Paint();
  back.setColor(Skia.Color(BACK));
  canvas.drawRect(Skia.XYWHRect(0, 0, W, H), back);

  const at = place(scene, W, H);
  const photo = Skia.Paint();
  photo.setColorFilter(Skia.ColorFilter.MakeMatrix(scene.matrix));
  canvas.drawImageRect(scene.image, Skia.XYWHRect(0, 0, scene.image.width(), scene.image.height()), Skia.XYWHRect(at.x, at.y, at.width, at.height), photo);

  for (const stroke of scene.strokes) {
    const paint = Skia.Paint();
    paint.setColor(Skia.Color(stroke.color));
    paint.setStrokeWidth(W * 0.018);
    paint.setAntiAlias(true);
    const points = stroke.points;
    for (let i = 0; i < points.length; i++) {
      const [x, y] = points[i];
      canvas.drawCircle(x * W, y * H, W * 0.009, paint);
      if (i) canvas.drawLine(points[i - 1][0] * W, points[i - 1][1] * H, x * W, y * H, paint);
    }
  }

  for (const item of scene.items) {
    const p = paragraph(item.text, item.color, item.size * W, W * 0.9);
    p.paint(canvas, item.x * W - W * 0.45, item.y * H - p.getHeight() / 2);
  }

  if (scene.caption.trim()) {
    const p = paragraph(scene.caption.trim(), '#FFFFFF', W * 0.045, W * 0.9);
    const top = H - p.getHeight() - W * 0.05;
    const shade = Skia.Paint();
    shade.setColor(Skia.Color('rgba(0,0,0,0.45)'));
    canvas.drawRect(Skia.XYWHRect(0, top - W * 0.02, W, p.getHeight() + W * 0.04), shade);
    p.paint(canvas, W * 0.05, top);
  }
}
REVO_EOF
cat > app/src/components/edit-store.ts <<'REVO_EOF'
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
REVO_EOF
cat > app/src/components/filters.ts <<'REVO_EOF'
// كل فلتر مصفوفة ألوان 4×5
const mix = (saturation: number, contrast = 1, light = 0, red = 0, green = 0, blue = 0) => {
  const r = 0.2126 * (1 - saturation);
  const g = 0.7152 * (1 - saturation);
  const b = 0.0722 * (1 - saturation);
  const shift = (1 - contrast) / 2 + light;
  const c = contrast;
  return [
    c * (r + saturation), c * g, c * b, 0, shift + red,
    c * r, c * (g + saturation), c * b, 0, shift + green,
    c * r, c * g, c * (b + saturation), 0, shift + blue,
    0, 0, 0, 1, 0,
  ];
};

export const filters: [string, number[]][] = [
  ['أصلي', mix(1)],
  ['ساطع', mix(1.05, 1.05, 0.08)],
  ['حيوي', mix(1.45, 1.12)],
  ['دافئ', mix(1.1, 1, 0, 0.08, 0.02, -0.06)],
  ['بارد', mix(1.05, 1, 0, -0.06, 0, 0.09)],
  ['ريفو', mix(0.95, 1.08, -0.01, 0.05, -0.03, 0.12)],
  ['ناعم', mix(0.8, 0.85, 0.05)],
  ['أبيض وأسود', mix(0, 1.1)],
  ['قديم', mix(0.25, 0.92, 0.02, 0.1, 0.04, -0.08)],
];
REVO_EOF
cat > app/src/components/photo-editor.tsx <<'REVO_EOF'
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { Canvas, createPicture, ImageFormat, Picture, Skia, SkImage } from '@shopify/react-native-skia';
import { ComponentProps, useEffect, useRef, useState } from 'react';
import { ActivityIndicator, Alert, GestureResponderEvent, KeyboardAvoidingView, Modal, PanResponder, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { drawScene, Item, paragraph, place, Scene, Stroke } from './compose';
import { Edited, Shape, useEditRequest } from './edit-store';
import { filters } from './filters';
import PersonAvatar from './person-avatar';

type Mode = '' | 'text' | 'stickers' | 'draw' | 'filters' | 'crop';

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');
const colors = ['#FFFFFF', '#000000', '#8B1CFF', '#E04BFF', '#4FA3FF', '#3DDC84', '#FFD23F', '#FF4D5E'];
const stickers = ['😂', '😍', '🥰', '😎', '🤩', '😢', '😡', '🤔', '🔥', '💜', '❤️', '✨', '🎉', '👑', '💯', '👏', '🙏', '🌹', '🌙', '☀️', '🎂', '📍', '⚡', '🎯'];
const clamp = (n: number, low: number, high: number) => Math.min(high, Math.max(low, n));

// تدوير الصورة ربع دورة
function turn(image: SkImage) {
  const w = image.height();
  const h = image.width();
  const surface = Skia.Surface.Make(w, h)!;
  const canvas = surface.getCanvas();
  canvas.translate(w, 0);
  canvas.rotate(90, 0, 0);
  canvas.drawImage(image, 0, 0);
  surface.flush();
  return surface.makeImageSnapshot();
}

// تصغير الصور الكبيرة لحتى يكون التعديل سريع
function load(base64: string) {
  const image = Skia.Image.MakeImageFromEncoded(Skia.Data.fromBase64(base64));
  if (!image) return null;
  const scale = Math.min(1, 1600 / Math.max(image.width(), image.height()));
  if (scale === 1) return image;
  const w = Math.round(image.width() * scale);
  const h = Math.round(image.height() * scale);
  const surface = Skia.Surface.Make(w, h)!;
  surface.getCanvas().drawImageRect(image, Skia.XYWHRect(0, 0, image.width(), image.height()), Skia.XYWHRect(0, 0, w, h), Skia.Paint());
  surface.flush();
  return surface.makeImageSnapshot();
}

function Round({ icon, label, on, onPress, small }: { icon?: ComponentProps<typeof Ionicons>['name']; label: string; on?: boolean; onPress: () => void; small?: boolean }) {
  return (
    <Pressable style={[s.round, small && s.small, on && s.roundOn]} onPress={onPress} accessibilityLabel={label}>
      {label === 'text' ? <Text style={s.aa}>Aa</Text>
        : label === 'stickers' ? <MaterialCommunityIcons name="sticker-emoji" size={25} color="#FFFFFF" />
        : <Ionicons name={icon!} size={small ? 20 : 25} color="#FFFFFF" />}
    </Pressable>
  );
}

function Colors({ value, pick }: { value: string; pick: (color: string) => void }) {
  return (
    <View style={s.colors}>
      {colors.map((color) => (
        <Pressable key={color} accessibilityLabel={`color ${color}`} onPress={() => pick(color)} style={[s.color, { backgroundColor: color }, value === color && s.colorOn]} />
      ))}
    </View>
  );
}

function Editor({ base64, story, avatar, done }: { base64: string; story: boolean; avatar: string; done: (result: Edited | null) => void }) {
  const insets = useSafeAreaInsets();
  const [image, setImage] = useState(() => load(base64));
  const [shape, setShape] = useState<Shape>(story ? 'story' : '1:1');
  const [view, setView] = useState({ zoom: 1, panX: 0, panY: 0 });
  const [filter, setFilter] = useState(0);
  const [strokes, setStrokes] = useState<Stroke[]>([]);
  const [items, setItems] = useState<Item[]>([]);
  const [caption, setCaption] = useState('');
  const [mode, setMode] = useState<Mode>('');
  const [ink, setInk] = useState('#FFFFFF');
  const [draft, setDraft] = useState({ id: 0, text: '', color: '#FFFFFF' });
  const [dragging, setDragging] = useState(false);
  const [stage, setStage] = useState({ width: 280, height: 500 });
  const [busy, setBusy] = useState(false);

  const ratios: Record<Shape, number> = { story: 9 / 16, '9:16': 9 / 16, '1:1': 1, '4:5': 4 / 5, '16:9': 16 / 9, original: image ? clamp(image.width() / image.height(), 0.5, 1.91) : 1 };
  const target = ratios[shape];
  const W = Math.min(stage.width, stage.height * target);
  const H = W / target;
  const scene: Scene | null = image
    ? { image, contain: shape === 'story', ...view, matrix: filters[filter][1], strokes, items, caption: story ? caption : '' }
    : null;
  // الشرح بيبين بخانته وقت التعديل، فما منرسمه مرتين بالمعاينة
  const picture = scene ? createPicture((canvas) => drawScene(canvas, { ...scene, caption: '' }, W, H), { width: W, height: H }) : null;

  // اللمس: رسم، أو تحريك كتابة/ملصق، أو تحريك الصورة، وإصبعين للتكبير
  const live = useRef({ mode, ink, view, items, W, H, scene });
  useEffect(() => { live.current = { mode, ink, view, items, W, H, scene }; });
  const [pan] = useState(() => {
    let grab = { id: 0, x: 0, y: 0, size: 0, zoom: 1, panX: 0, panY: 0, dx: 0, dy: 0, distance: 0, moved: false };
    const spread = (e: GestureResponderEvent) => {
      const [a, b] = e.nativeEvent.touches ?? [];
      return a && b ? Math.hypot(a.pageX - b.pageX, a.pageY - b.pageY) : 0;
    };
    const hit = (x: number, y: number) => [...live.current.items].reverse().find((item) => {
      const { W, H } = live.current;
      const p = paragraph(item.text, item.color, item.size * W, W * 0.9);
      return Math.abs(x - item.x * W) < Math.max(30, p.getLongestLine() / 2) && Math.abs(y - item.y * H) < Math.max(26, p.getHeight() / 2);
    });
    const begin = (e: GestureResponderEvent, id: number, dx: number, dy: number) => {
      const now = live.current;
      const item = now.items.find((i) => i.id === id);
      const at = now.scene ? place(now.scene, now.W, now.H) : { panX: 0, panY: 0 };
      grab = { id, x: item?.x ?? 0, y: item?.y ?? 0, size: item?.size ?? 0, zoom: now.view.zoom, panX: at.panX, panY: at.panY, dx, dy, distance: spread(e), moved: grab.moved };
    };
    const change = (id: number, next: Partial<Item>) => setItems((list) => list.map((i) => (i.id === id ? { ...i, ...next } : i)));
    return PanResponder.create({
      onStartShouldSetPanResponder: () => true,
      onMoveShouldSetPanResponder: () => true,
      onPanResponderTerminationRequest: () => false,
      onPanResponderGrant: (e) => {
        const { locationX: x, locationY: y } = e.nativeEvent;
        const { mode, ink, W, H } = live.current;
        grab.moved = false;
        if (mode === 'draw') {
          grab = { ...grab, x, y };
          setStrokes((list) => [...list, { color: ink, points: [[x / W, y / H]] }]);
          return;
        }
        begin(e, hit(x, y)?.id ?? 0, 0, 0);
      },
      onPanResponderMove: (e, g) => {
        const { mode, W, H } = live.current;
        if (mode === 'draw') {
          const point: [number, number] = [(grab.x + g.dx) / W, (grab.y + g.dy) / H];
          setStrokes((list) => list.map((stroke, i) => (i === list.length - 1 ? { ...stroke, points: [...stroke.points, point] } : stroke)));
          return;
        }
        const distance = spread(e);
        if (!!distance !== !!grab.distance) return begin(e, grab.id, g.dx, g.dy);
        if (Math.hypot(g.dx, g.dy) > 6) grab.moved = true;
        if (distance) {
          grab.moved = true;
          const factor = distance / grab.distance;
          if (grab.id) return change(grab.id, { size: clamp(grab.size * factor, 0.03, 0.5) });
          return setView({ panX: grab.panX, panY: grab.panY, zoom: clamp(grab.zoom * factor, 1, 4) });
        }
        const dx = (g.dx - grab.dx) / W;
        const dy = (g.dy - grab.dy) / H;
        if (grab.id) {
          if (grab.moved) setDragging(true);
          return change(grab.id, { x: clamp(grab.x + dx, 0, 1), y: clamp(grab.y + dy, 0, 1) });
        }
        setView({ zoom: grab.zoom, panX: grab.panX + dx, panY: grab.panY + dy });
      },
      onPanResponderRelease: (_, g) => {
        const { mode, H, items } = live.current;
        setDragging(false);
        const item = items.find((i) => i.id === grab.id);
        if (mode === 'draw' || !item) return;
        // سحبها لتحت = حذف، وكبسة = تعديل
        if (grab.moved && grab.y + (g.dy - grab.dy) / H > 0.9) setItems((list) => list.filter((i) => i.id !== item.id));
        else if (!grab.moved) {
          setDraft({ id: item.id, text: item.text, color: item.color });
          setMode('text');
        }
      },
    });
  });

  const toggle = (next: Mode) => setMode((now) => (now === next ? '' : next));
  const reset = () => setView({ zoom: 1, panX: 0, panY: 0 });
  const add = (text: string, color: string, size: number) =>
    setItems((list) => [...list, { id: Date.now(), text, color, size, x: 0.5, y: 0.45 }]);

  function write() {
    setDraft({ id: 0, text: '', color: '#FFFFFF' });
    setMode('text');
  }

  function finishText() {
    const text = draft.text.trim();
    if (draft.id) setItems((list) => (text ? list.map((i) => (i.id === draft.id ? { ...i, text, color: draft.color } : i)) : list.filter((i) => i.id !== draft.id)));
    else if (text) add(text, draft.color, 0.09);
    setMode('');
  }

  function save() {
    if (!scene || busy) return;
    setBusy(true);
    // مهلة صغيرة حتى يبين مؤشر الانتظار
    setTimeout(() => {
      try {
        const natural = W / place(scene, W, H).scale;
        const width = story ? 1080 : Math.round(clamp(natural, 320, 1080));
        const height = Math.round(width / target);
        const surface = Skia.Surface.Make(width, height)!;
        drawScene(surface.getCanvas(), scene, width, height);
        surface.flush();
        done({ base64: surface.makeImageSnapshot().encodeToBase64(ImageFormat.JPEG, 82), width, height });
      } catch (e: any) {
        setBusy(false);
        Alert.alert('خطأ', e.message);
      }
    }, 50);
  }

  const thumb = image ? 66 / Math.min(image.width(), image.height()) : 0;

  return (
    <KeyboardAvoidingView behavior="padding" style={[s.screen, { paddingTop: insets.top + 8, paddingBottom: insets.bottom + 8 }]}>
      <View style={[s.card, { marginHorizontal: story ? 44 : 14 }]}>
        <View style={s.stage} onLayout={(e) => setStage(e.nativeEvent.layout)}>
          {picture ? (
            <View style={{ width: W, height: H, borderRadius: 18, overflow: 'hidden' }} {...pan.panHandlers} testID="frame">
              <View pointerEvents="none">
                <Canvas style={{ width: W, height: H }}>
                  <Picture picture={picture} />
                </Canvas>
                {dragging && (
                  <View style={s.trash}><Ionicons name="trash-outline" size={26} color="#FFFFFF" /></View>
                )}
              </View>
            </View>
          ) : <Text style={s.muted}>ما قدرت افتح هالصورة، جرب غيرها</Text>}
        </View>
        {story && mode === '' && (
          <TextInput style={s.caption} placeholder="إضافة شرح توضيحي... ✍️" placeholderTextColor="#B9A6E8" value={caption} onChangeText={setCaption} maxLength={150} multiline />
        )}
      </View>

      <View style={[s.close, { top: insets.top + 30 }]}>
        <Round icon="close" label="cancel edit" onPress={() => done(null)} />
      </View>
      {story && (
        <Pressable style={[s.music, { top: insets.top + 16 }]} onPress={soon}>
          <Ionicons name="volume-medium" size={18} color="#FFFFFF" />
          <Text style={s.white}>إضافة موسيقى ✨</Text>
        </Pressable>
      )}
      <View style={[s.side, { top: insets.top + 30 }]}>
        <Round label="text" on={mode === 'text'} onPress={write} />
        <Round label="stickers" on={mode === 'stickers'} onPress={() => toggle('stickers')} />
        <Round icon="musical-notes-outline" label="music" onPress={soon} />
        <Round icon="brush-outline" label="draw" on={mode === 'draw'} onPress={() => toggle('draw')} />
        <Round icon="sparkles" label="filters" on={mode === 'filters'} onPress={() => toggle('filters')} />
        <Round icon="download-outline" label="download" onPress={soon} />
        <Round icon="link" label="link" onPress={soon} />
        <Round icon={mode === 'crop' ? 'chevron-up' : 'chevron-down'} label="crop" small on={mode === 'crop'} onPress={() => toggle('crop')} />
      </View>

      {mode === 'text' && (
        <View style={s.typing}>
          <TextInput style={[s.big, { color: draft.color }]} autoFocus multiline maxLength={120} value={draft.text}
            onChangeText={(text) => setDraft({ ...draft, text })} placeholder="اكتب..." placeholderTextColor="#A7A3C2" />
          <Colors value={draft.color} pick={(color) => setDraft({ ...draft, color })} />
          <Pressable style={s.done} onPress={finishText}><Text style={s.white}>تم</Text></Pressable>
        </View>
      )}

      <View style={s.bottom}>
        {mode === 'stickers' && (
          <ScrollView style={{ maxHeight: 170 }} contentContainerStyle={s.stickers}>
            {stickers.map((sticker) => (
              <Pressable key={sticker} onPress={() => { add(sticker, '#FFFFFF', 0.18); setMode(''); }}>
                <Text style={s.sticker}>{sticker}</Text>
              </Pressable>
            ))}
          </ScrollView>
        )}
        {mode === 'draw' && (
          <View style={s.panel}>
            <Colors value={ink} pick={setInk} />
            <View style={s.line}>
              <Round icon="arrow-undo" label="undo" small onPress={() => setStrokes((list) => list.slice(0, -1))} />
              <Pressable style={s.done} onPress={() => setMode('')}><Text style={s.white}>تم</Text></Pressable>
            </View>
          </View>
        )}
        {mode === 'filters' && image && (
          <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={s.filters}>
            {filters.map(([name, matrix], i) => (
              <Pressable key={name} style={s.filter} onPress={() => setFilter(i)}>
                <View style={[s.thumb, filter === i && s.thumbOn]} pointerEvents="none">
                  <Canvas style={{ width: 66, height: 66 }}>
                    <Picture picture={createPicture((canvas) => drawScene(canvas, { image, contain: false, zoom: 1, panX: 0, panY: 0, matrix, strokes: [], items: [], caption: '' }, 66, 66))} />
                  </Canvas>
                </View>
                <Text style={[s.muted, filter === i && s.white]}>{name}</Text>
              </Pressable>
            ))}
          </ScrollView>
        )}
        {mode === 'crop' && (
          <View style={s.panel}>
            <View style={s.line}>
              {((story ? [['story', 'كاملة'], ['9:16', '9:16'], ['4:5', '4:5'], ['1:1', 'مربع']] : [['original', 'أصلي'], ['1:1', 'مربع'], ['4:5', '4:5'], ['16:9', '16:9'], ['9:16', '9:16']]) as [Shape, string][]).map(([key, label]) => (
                <Pressable key={key} style={[s.chip, shape === key && s.chipOn]} onPress={() => { setShape(key); reset(); }}>
                  <Text style={[s.muted, shape === key && s.white]}>{label}</Text>
                </Pressable>
              ))}
            </View>
            <View style={s.line}>
              <Round icon="refresh" label="rotate" small onPress={() => { if (image) { setImage(turn(image)); reset(); } }} />
              <Round icon="remove" label="zoom out" small onPress={() => setView({ ...view, zoom: clamp(view.zoom / 1.25, 1, 4) })} />
              <Round icon="add" label="zoom in" small onPress={() => setView({ ...view, zoom: clamp(view.zoom * 1.25, 1, 4) })} />
            </View>
          </View>
        )}
        {mode === '' && (story ? (
          <View style={s.publish}>
            <Pressable style={s.send} onPress={save} disabled={busy} accessibilityLabel="publish">
              {busy ? <ActivityIndicator color="#FFFFFF" /> : <Ionicons name="send" size={26} color="#FFFFFF" />}
            </Pressable>
            <Pressable style={s.pill} onPress={soon}>
              <View style={s.star}><Ionicons name="star" size={16} color="#FFFFFF" /></View>
              <Text style={s.pillText} numberOfLines={1}>الأصدقاء...</Text>
            </Pressable>
            <Pressable style={s.pill} onPress={save} disabled={busy}>
              <PersonAvatar url={avatar} size={30} />
              <Text style={s.pillText}>قصتك</Text>
            </Pressable>
          </View>
        ) : (
          <Pressable style={s.next} onPress={save} disabled={busy}>
            {busy ? <ActivityIndicator color="#FFFFFF" /> : <Text style={s.pillText}>التالي</Text>}
          </Pressable>
        ))}
      </View>
    </KeyboardAvoidingView>
  );
}

export default function PhotoEditor() {
  const request = useEditRequest();
  return (
    <Modal visible={!!request} animationType="slide" onRequestClose={() => request?.done(null)}>
      {request && <Editor base64={request.base64} story={request.story} avatar={request.avatar} done={request.done} />}
    </Modal>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#0A0718' },
  card: { flex: 1, borderRadius: 18, backgroundColor: '#120B24', overflow: 'hidden' },
  stage: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  caption: { color: '#FFFFFF', textAlign: 'right', paddingHorizontal: 16, paddingVertical: 12, fontSize: 15, maxHeight: 80 },
  close: { position: 'absolute', left: 14 },
  music: { position: 'absolute', alignSelf: 'center', flexDirection: 'row', alignItems: 'center', gap: 6, paddingHorizontal: 14, height: 34, borderRadius: 17, borderWidth: 1, borderColor: '#3A3360', backgroundColor: 'rgba(21, 17, 46, 0.85)' },
  side: { position: 'absolute', right: 8, gap: 10, alignItems: 'center' },
  round: { width: 44, height: 44, borderRadius: 22, borderWidth: 1, borderColor: '#3A3360', backgroundColor: 'rgba(21, 17, 46, 0.85)', alignItems: 'center', justifyContent: 'center' },
  small: { width: 38, height: 38, borderRadius: 19 },
  roundOn: { backgroundColor: '#8B1CFF', borderColor: '#B26BFF' },
  aa: { color: '#FFFFFF', fontSize: 19, fontWeight: '700' },
  trash: { position: 'absolute', bottom: 8, alignSelf: 'center', width: 48, height: 48, borderRadius: 24, backgroundColor: 'rgba(255, 77, 94, 0.9)', alignItems: 'center', justifyContent: 'center' },
  typing: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, backgroundColor: 'rgba(5, 3, 26, 0.88)', justifyContent: 'center', alignItems: 'center', gap: 20, padding: 20 },
  big: { alignSelf: 'stretch', fontSize: 32, textAlign: 'center', fontWeight: '700' },
  colors: { flexDirection: 'row', justifyContent: 'center', gap: 10 },
  color: { width: 28, height: 28, borderRadius: 14, borderWidth: 1.5, borderColor: '#5A5480' },
  colorOn: { borderWidth: 3, borderColor: '#B26BFF', transform: [{ scale: 1.2 }] },
  done: { height: 38, paddingHorizontal: 26, borderRadius: 19, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
  bottom: { paddingTop: 10, minHeight: 66, justifyContent: 'center' },
  panel: { gap: 12, paddingHorizontal: 10 },
  line: { flexDirection: 'row-reverse', justifyContent: 'center', alignItems: 'center', gap: 10 },
  stickers: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'center', gap: 12, paddingHorizontal: 12 },
  sticker: { fontSize: 34 },
  filters: { paddingHorizontal: 12, gap: 10 },
  filter: { alignItems: 'center', gap: 4 },
  thumb: { borderRadius: 10, borderWidth: 2, borderColor: 'transparent', overflow: 'hidden' },
  thumbOn: { borderColor: '#B26BFF' },
  chip: { minWidth: 56, height: 34, borderRadius: 17, borderWidth: 1, borderColor: '#2A2550', alignItems: 'center', justifyContent: 'center', paddingHorizontal: 10 },
  chipOn: { backgroundColor: '#8B1CFF', borderColor: '#B26BFF' },
  muted: { color: '#A7A3C2', fontSize: 12 },
  white: { color: '#FFFFFF', fontSize: 13, fontWeight: '700' },
  publish: { flexDirection: 'row', alignItems: 'center', gap: 8, paddingHorizontal: 12 },
  send: { width: 52, height: 52, borderRadius: 26, backgroundColor: '#8B4BFF', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 12px #8B1CFF' },
  pill: { flex: 1, flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'center', gap: 8, height: 52, borderRadius: 26, borderWidth: 1, borderColor: '#2F2955', backgroundColor: '#15112E' },
  pillText: { color: '#FFFFFF', fontSize: 15, fontWeight: '700' },
  star: { width: 26, height: 26, borderRadius: 13, backgroundColor: '#22C55E', alignItems: 'center', justifyContent: 'center' },
  next: { marginHorizontal: 14, height: 50, borderRadius: 25, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
});
REVO_EOF
cat > app/src/components/ratio.ts <<'REVO_EOF'
// قياس الصورة محفوظ باسم الملف، متل 123_1080x1350.jpg
export function ratio(url: string) {
  const size = url.match(/_(\d+)x(\d+)\.jpg$/);
  if (!size) return 1;
  return Math.min(1.91, Math.max(0.5, Number(size[1]) / Number(size[2])));
}
REVO_EOF
git add app/src app/package.json app/package-lock.json
rm -f "revo-editor.sh"
git rm -q --ignore-unmatch revo-editor.sh revo-studio.sh
rm -f revo-studio.sh
git commit -qm "story studio: text, stickers, drawing, filters, crop"
echo "✅ تم التحديث"
