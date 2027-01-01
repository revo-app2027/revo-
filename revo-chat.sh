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
      if (event === 'SIGNED_OUT') { go('index'); clearPosts(); clearChats(); }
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
    </View>
  );
}

const s = StyleSheet.create({
  app: { flex: 1, backgroundColor: '#05031A' },
  page: { flex: 1 },
  hidden: { display: 'none' },
});
REVO_EOF
cat > app/src/app/messages.tsx <<'REVO_EOF'
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { useEffect, useState } from 'react';
import { Alert, Pressable, RefreshControl, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { clock, day, loadMessages, loadPeople, Message, openChat, useChats } from '../components/chats';
import Header from '../components/header';
import PersonAvatar from '../components/person-avatar';
import { usePosts } from '../components/posts';
import { go, useTab } from '../components/tabs-state';

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');
const filters = ['الكل', 'غير مقروءة', 'الدراسة', 'المجموعات'];

export default function Messages() {
  const { me, messages, people, loading } = useChats();
  const { following } = usePosts();
  const tab = useTab();
  const [query, setQuery] = useState('');
  const [filter, setFilter] = useState(0);

  useEffect(() => { if (tab === 'messages') loadMessages(true); }, [tab]);
  useEffect(() => { loadPeople(following); }, [following]);

  // محادثة لكل شخص: آخر رسالة وعدد غير المقروءة
  const chats = new Map<string, { last: Message; unread: number }>();
  for (const m of messages) {
    const other = m.sender_id === me ? m.receiver_id : m.sender_id;
    const chat = chats.get(other) ?? { last: m, unread: 0 };
    if (m.receiver_id === me && !m.read_at) chat.unread += 1;
    chats.set(other, chat);
  }

  const name = (id: string) => people[id]?.name || people[id]?.username || 'مستخدم REVO';
  const text = query.trim().toLowerCase();
  const shown = [...chats].filter(([id, chat]) =>
    (filter !== 1 || chat.unread > 0) &&
    (!text || name(id).toLowerCase().includes(text) || (people[id]?.username ?? '').includes(text)));
  const circles = [...new Set([...chats.keys(), ...following])].slice(0, 12);

  return (
    <SafeAreaView style={s.screen} edges={['top', 'left', 'right']}>
      <Header
        left={
          <Pressable onPress={() => go('search')} hitSlop={10} accessibilityLabel="new chat">
            <Ionicons name="create-outline" size={30} color="#FFFFFF" />
          </Pressable>
        }
        right={
          <Pressable onPress={soon} hitSlop={10}>
            <MaterialCommunityIcons name="format-list-bulleted" size={32} color="#FFFFFF" />
          </Pressable>
        }
      />
      <ScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={{ paddingBottom: 12 }}
        refreshControl={<RefreshControl refreshing={loading && tab === 'messages' && messages.length === 0} onRefresh={() => loadMessages(true)} tintColor="#8B1CFF" colors={['#8B1CFF']} progressBackgroundColor="#0D0A24" />}>
        <View style={s.box}>
          <Ionicons name="search" size={22} color="#A7A3C2" />
          <TextInput style={s.input} placeholder="بحث" placeholderTextColor="#A7A3C2" value={query} onChangeText={setQuery} />
        </View>

        <ScrollView horizontal showsHorizontalScrollIndicator={false} style={s.flip} contentContainerStyle={s.circles}>
          <Pressable style={[s.circle, s.flip]} onPress={soon}>
            <View style={s.add}><Ionicons name="add" size={30} color="#A7A3C2" /></View>
            <Text style={s.muted}>ملاحظتك</Text>
          </Pressable>
          {circles.map((id) => (
            <Pressable key={id} style={[s.circle, s.flip]} onPress={() => openChat(id)}>
              <PersonAvatar url={people[id]?.avatar_url} size={66} />
              <Text style={s.circleName} numberOfLines={1}>{name(id)}</Text>
            </Pressable>
          ))}
        </ScrollView>

        <View style={s.filters}>
          <Pressable style={s.tune} onPress={soon}><Ionicons name="options-outline" size={20} color="#FFFFFF" /></Pressable>
          {filters.map((label, i) => (
            <Pressable key={label} style={[s.chip, filter === i && s.chipOn]} onPress={() => (i < 2 ? setFilter(i) : soon())}>
              <Text style={[s.chipText, filter === i && { color: '#FFFFFF', fontWeight: '700' }]}>{label}</Text>
            </Pressable>
          ))}
        </View>

        {shown.map(([id, { last, unread }]) => {
          const official = people[id]?.username === 'revo' || people[id]?.username === 'revo_official';
          return (
            <Pressable key={id} style={s.row} onPress={() => openChat(id)}>
              <PersonAvatar url={people[id]?.avatar_url} size={60} />
              <View style={s.middle}>
                <View style={s.nameRow}>
                  <Text style={s.name} numberOfLines={1}>{name(id)}</Text>
                  {official && <MaterialCommunityIcons name="check-decagram" size={17} color="#8B4BFF" />}
                </View>
                <Text style={[s.preview, unread > 0 && { color: '#FFFFFF' }]} numberOfLines={2}>
                  {last.sender_id === me ? 'أنت: ' : ''}{last.body}
                </Text>
              </View>
              <View style={s.side}>
                <Text style={s.muted}>{day(last.created_at) === 'اليوم' ? clock(last.created_at) : day(last.created_at)}</Text>
                {unread > 0 && <View style={s.badge}><Text style={s.badgeText}>{unread}</Text></View>}
              </View>
            </Pressable>
          );
        })}
        {shown.length === 0 && <Text style={s.none}>{text || filter === 1 ? 'ما في نتائج' : 'ما في محادثات بعد. اكبس ✎ لتراسل حدا'}</Text>}
      </ScrollView>
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A' },
  box: { flexDirection: 'row-reverse', alignItems: 'center', gap: 10, margin: 14, paddingHorizontal: 16, height: 46, borderRadius: 12, backgroundColor: '#1A1730' },
  input: { flex: 1, color: '#FFFFFF', textAlign: 'right' },
  flip: { transform: [{ scaleX: -1 }] },
  circles: { paddingHorizontal: 12, gap: 14 },
  circle: { alignItems: 'center', gap: 4, width: 70 },
  add: { width: 66, height: 66, borderRadius: 33, backgroundColor: '#15112E', borderWidth: 1, borderColor: '#2A2550', alignItems: 'center', justifyContent: 'center' },
  circleName: { color: '#FFFFFF', fontSize: 12 },
  muted: { color: '#A7A3C2', fontSize: 12 },
  filters: { flexDirection: 'row-reverse', alignItems: 'center', gap: 7, paddingHorizontal: 10, paddingVertical: 14 },
  tune: { width: 38, height: 38, borderRadius: 19, borderWidth: 1, borderColor: '#2A2550', alignItems: 'center', justifyContent: 'center' },
  chip: { flexGrow: 1, height: 36, borderRadius: 18, borderWidth: 1, borderColor: '#2A2550', alignItems: 'center', justifyContent: 'center', paddingHorizontal: 8 },
  chipOn: { backgroundColor: '#8B1CFF', borderColor: '#B26BFF', boxShadow: '0 0 10px #8B1CFF' },
  chipText: { color: '#A7A3C2', fontSize: 12 },
  row: { flexDirection: 'row-reverse', alignItems: 'center', gap: 12, marginHorizontal: 14, paddingVertical: 12, borderBottomWidth: 1, borderColor: '#1C1838' },
  middle: { flex: 1, alignItems: 'flex-end', gap: 2 },
  nameRow: { flexDirection: 'row-reverse', alignItems: 'center', gap: 5 },
  name: { color: '#FFFFFF', fontSize: 16, fontWeight: '800', flexShrink: 1 },
  preview: { color: '#A7A3C2', fontSize: 13, textAlign: 'right' },
  side: { alignItems: 'flex-start', gap: 8, minWidth: 44 },
  badge: { minWidth: 22, height: 22, borderRadius: 11, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center', paddingHorizontal: 6 },
  badgeText: { color: '#FFFFFF', fontSize: 12, fontWeight: '700' },
  none: { color: '#A7A3C2', textAlign: 'center', marginTop: 30, paddingHorizontal: 20 },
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
cat > app/src/components/login.tsx <<'REVO_EOF'
import { useState } from 'react';
import { Alert, Image, Pressable, StyleSheet, Text, TextInput } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { supabase } from '../lib/supabase';
import { img } from './icons';

// رسائل الخطأ بالعربي
function arabic(message: string) {
  if (/invalid login credentials/i.test(message)) return 'الإيميل أو كلمة السر غلط';
  if (/already registered/i.test(message)) return 'هالإيميل إلو حساب، سجل دخول';
  if (/password should be/i.test(message)) return 'كلمة السر ضعيفة، لازم 6 أحرف على الأقل';
  if (/email/i.test(message) && /invalid|validate/i.test(message)) return 'الإيميل مو صحيح';
  if (/rate limit|security purposes/i.test(message)) return 'محاولات كتير، استنى شوي وجرب';
  if (/network/i.test(message)) return 'ما في اتصال بالإنترنت';
  if (/expired|invalid.*token|token.*invalid/i.test(message)) return 'الرمز غلط أو منتهي';
  return message;
}

export default function Login() {
  const [mode, setMode] = useState<'login' | 'signup' | 'forgot' | 'code'>('login');
  const [username, setUsername] = useState('');
  const [name, setName] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [code, setCode] = useState('');
  const [busy, setBusy] = useState(false);

  async function run(task: () => Promise<void>) {
    setBusy(true);
    try {
      await task();
    } catch (e: any) {
      Alert.alert('خطأ', arabic(e.message));
    }
    setBusy(false);
  }

  const signIn = () => run(async () => {
    if (!email.trim() || !password) throw new Error('اكتب الإيميل وكلمة السر');
    const { error } = await supabase.auth.signInWithPassword({ email: email.trim(), password });
    if (error) throw error;
  });

  const signUp = () => run(async () => {
    const user = username.trim().toLowerCase();
    if (!/^[a-z0-9_.]{3,20}$/.test(user)) throw new Error('اسم المستخدم: من 3 لـ 20، أحرف إنكليزية وأرقام و _ و . بس');
    if (!email.trim()) throw new Error('اكتب الإيميل');
    if (password.length < 6) throw new Error('كلمة السر لازم 6 أحرف على الأقل');
    const free = await supabase.rpc('username_available', { u: user });
    if (free.error) throw free.error;
    if (!free.data) throw new Error('اسم المستخدم محجوز، جرب غيره');
    const { data, error } = await supabase.auth.signUp({ email: email.trim(), password });
    if (error) throw error;
    if (data.session && data.user) {
      const profile = await supabase.from('profiles').upsert({ id: data.user.id, username: user, name: name.trim() });
      if (profile.error) throw new Error('انعمل الحساب، بس حط اسم المستخدم من تعديل الملف');
    }
  });

  const sendCode = () => run(async () => {
    const { error } = await supabase.auth.resetPasswordForEmail(email.trim());
    if (error) throw error;
    setPassword('');
    setMode('code');
  });

  const changePassword = () => run(async () => {
    if (password.length < 6) throw new Error('كلمة السر لازم 6 أحرف على الأقل');
    const check = await supabase.auth.verifyOtp({ email: email.trim(), token: code.trim(), type: 'recovery' });
    if (check.error) throw check.error;
    const { error } = await supabase.auth.updateUser({ password });
    if (error) throw error;
    Alert.alert('تم', 'تغيّرت كلمة السر');
  });

  const main = mode === 'login' ? signIn : mode === 'signup' ? signUp : mode === 'forgot' ? sendCode : changePassword;
  const title = mode === 'login' ? 'تسجيل الدخول' : mode === 'signup' ? 'إنشاء الحساب' : mode === 'forgot' ? 'ابعت الرمز' : 'غيّر كلمة السر';

  return (
    <SafeAreaView style={s.screen}>
      <Image source={{ uri: img.logo }} style={s.logo} resizeMode="contain" />
      {mode === 'signup' && (
        <>
          <TextInput style={s.input} placeholder="اسم المستخدم (بالإنكليزي)" placeholderTextColor="#A7A3C2"
            autoCapitalize="none" autoCorrect={false} value={username} onChangeText={setUsername} />
          <TextInput style={s.input} placeholder="الاسم" placeholderTextColor="#A7A3C2" value={name} onChangeText={setName} />
        </>
      )}
      <TextInput style={s.input} placeholder="الإيميل" placeholderTextColor="#A7A3C2"
        autoCapitalize="none" keyboardType="email-address" value={email} onChangeText={setEmail} />
      {mode === 'code' && (
        <>
          <Text style={s.link}>بعتنالك رمز، شوف الإيميل و Spam</Text>
          <TextInput style={s.input} placeholder="الرمز" placeholderTextColor="#A7A3C2"
            keyboardType="number-pad" value={code} onChangeText={setCode} />
        </>
      )}
      {mode !== 'forgot' && (
        <TextInput style={s.input} placeholder={mode === 'code' ? 'كلمة السر الجديدة' : 'كلمة السر'}
          placeholderTextColor="#A7A3C2" secureTextEntry value={password} onChangeText={setPassword} />
      )}
      <Pressable style={s.button} disabled={busy} onPress={main}>
        <Text style={s.text}>{busy ? '...' : title}</Text>
      </Pressable>
      {mode === 'login' ? (
        <>
          <Pressable disabled={busy} onPress={() => setMode('forgot')}>
            <Text style={s.link}>نسيت كلمة السر؟</Text>
          </Pressable>
          <Pressable disabled={busy} onPress={() => setMode('signup')}>
            <Text style={s.link}>إنشاء حساب جديد</Text>
          </Pressable>
        </>
      ) : (
        <Pressable disabled={busy} onPress={() => setMode('login')}>
          <Text style={s.link}>رجوع</Text>
        </Pressable>
      )}
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A', justifyContent: 'center', padding: 24, gap: 14 },
  logo: { alignSelf: 'center', width: 220, height: 70, marginBottom: 20 },
  input: { backgroundColor: '#0D0A24', color: '#FFFFFF', borderRadius: 14, borderWidth: 1, borderColor: '#2F6BFF', padding: 14, textAlign: 'right' },
  button: { backgroundColor: '#8B1CFF', borderRadius: 14, padding: 15, alignItems: 'center' },
  text: { color: '#FFFFFF', fontWeight: '700', fontSize: 16 },
  link: { color: '#A7A3C2', textAlign: 'center', padding: 8 },
});
REVO_EOF
cat > app/src/components/user-view.tsx <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { useEffect, useState } from 'react';
import { ActivityIndicator, Alert, Image, Modal, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { supabase } from '../lib/supabase';
import { openChat } from './chats';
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
  buttons: { flexDirection: 'row-reverse', gap: 10, margin: 16 },
  follow: { flex: 1, height: 44, borderRadius: 12, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
  followed: { backgroundColor: '#0D0A24', borderWidth: 1, borderColor: '#35305C' },
  followText: { color: '#FFFFFF', fontWeight: '700' },
  grid: { flexDirection: 'row-reverse', flexWrap: 'wrap' },
  cell: { width: '33.33%', aspectRatio: 1, padding: 1 },
  thumb: { width: '100%', height: '100%' },
  viewer: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, backgroundColor: 'rgba(5, 3, 26, 0.97)', justifyContent: 'center', gap: 14 },
  big: { width: '100%', aspectRatio: 1 },
});
REVO_EOF
cat > app/src/components/chat.tsx <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { useEffect, useState } from 'react';
import { ActivityIndicator, Alert, FlatList, KeyboardAvoidingView, Modal, Pressable, StyleSheet, Text, TextInput, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { clock, closeChat, day, deleteMessage, markRead, Message, sendMessage, useChats } from './chats';
import PersonAvatar from './person-avatar';

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');

function Page({ id }: { id: string }) {
  const { me, messages, people } = useChats();
  const insets = useSafeAreaInsets();
  const [text, setText] = useState('');
  const [sending, setSending] = useState(false);
  const person = people[id];
  const list = messages.filter((m) => m.sender_id === id || m.receiver_id === id);

  useEffect(() => { markRead(id); }, [id, messages]);

  async function send() {
    const body = text.trim();
    if (!body || sending) return;
    setSending(true);
    try {
      await sendMessage(id, body);
      setText('');
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    }
    setSending(false);
  }

  const remove = (message: Message) => Alert.alert('حذف الرسالة', 'بتنحذف من عند الطرفين', [
    { text: 'إلغاء', style: 'cancel' },
    { text: 'حذف', style: 'destructive', onPress: () => { deleteMessage(message.id); } },
  ]);

  return (
    <KeyboardAvoidingView behavior="padding" style={[s.screen, { paddingTop: insets.top, paddingBottom: insets.bottom }]}>
      <View style={s.top}>
        <Pressable onPress={closeChat} hitSlop={12} accessibilityLabel="back">
          <Ionicons name="arrow-forward" size={28} color="#FFFFFF" />
        </Pressable>
        <PersonAvatar url={person?.avatar_url} size={46} />
        <View style={s.names}>
          <Text style={s.title} numberOfLines={1}>{person?.name || person?.username || 'مستخدم REVO'}</Text>
          {person?.username ? <Text style={s.sub}>@{person.username}</Text> : null}
        </View>
        <Pressable onPress={soon} hitSlop={8}><Ionicons name="call-outline" size={24} color="#FFFFFF" /></Pressable>
        <Pressable onPress={soon} hitSlop={8}><Ionicons name="videocam-outline" size={26} color="#FFFFFF" /></Pressable>
        <Pressable onPress={soon} hitSlop={8}><Ionicons name="ellipsis-vertical" size={22} color="#FFFFFF" /></Pressable>
      </View>

      <FlatList
        inverted={list.length > 0}
        data={list}
        keyExtractor={(m) => m.id}
        contentContainerStyle={s.list}
        keyboardShouldPersistTaps="handled"
        ListEmptyComponent={<Text style={s.none}>ابعت أول رسالة 👋</Text>}
        renderItem={({ item, index }) => {
          const mine = item.sender_id === me;
          const older = list[index + 1];
          const newDay = !older || day(older.created_at) !== day(item.created_at);
          return (
            <View>
              {newDay && <Text style={s.day}>{day(item.created_at)}</Text>}
              <Pressable onLongPress={mine ? () => remove(item) : undefined} style={[s.bubble, mine ? s.mine : s.theirs]}>
                <Text style={s.body}>{item.body}</Text>
                <View style={s.meta}>
                  {mine && <Ionicons name={item.read_at ? 'checkmark-done' : 'checkmark'} size={15} color={item.read_at ? '#B26BFF' : '#A7A3C2'} />}
                  <Text style={s.time}>{clock(item.created_at)}</Text>
                </View>
              </Pressable>
            </View>
          );
        }}
      />

      <View style={s.bar}>
        <View style={s.pill}>
          <Pressable onPress={soon} hitSlop={6}><Ionicons name="mic-outline" size={24} color="#A7A3C2" /></Pressable>
          <Pressable onPress={soon} hitSlop={6}><Ionicons name="attach" size={26} color="#A7A3C2" /></Pressable>
          <TextInput style={s.input} placeholder="اكتب رسالة..." placeholderTextColor="#A7A3C2" value={text} onChangeText={setText} maxLength={2000} multiline />
          <Pressable onPress={soon} hitSlop={6}><Ionicons name="happy-outline" size={24} color="#A7A3C2" /></Pressable>
          <Pressable style={s.send} onPress={send} disabled={sending} accessibilityLabel="send">
            {sending ? <ActivityIndicator color="#FFFFFF" /> : <Ionicons name="paper-plane-outline" size={22} color="#FFFFFF" />}
          </Pressable>
        </View>
      </View>
    </KeyboardAvoidingView>
  );
}

export default function Chat() {
  const { open } = useChats();
  return (
    <Modal visible={!!open} animationType="slide" onRequestClose={closeChat}>
      {open ? <Page key={open} id={open} /> : null}
    </Modal>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#0A0718' },
  top: { flexDirection: 'row-reverse', alignItems: 'center', gap: 12, paddingHorizontal: 12, paddingVertical: 10, borderBottomWidth: 1, borderColor: '#2A1F66' },
  names: { flex: 1, alignItems: 'flex-end' },
  title: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
  sub: { color: '#A7A3C2', fontSize: 12 },
  list: { padding: 14, flexGrow: 1 },
  none: { color: '#A7A3C2', textAlign: 'center', marginTop: 60 },
  day: { alignSelf: 'center', color: '#A7A3C2', fontSize: 12, backgroundColor: '#15112E', borderRadius: 14, borderWidth: 1, borderColor: '#2A2550', paddingHorizontal: 14, paddingVertical: 4, marginVertical: 8, overflow: 'hidden' },
  bubble: { maxWidth: '82%', borderRadius: 18, borderWidth: 1, paddingHorizontal: 14, paddingVertical: 8, marginVertical: 5 },
  mine: { alignSelf: 'flex-end', backgroundColor: '#2E1A52', borderColor: '#8B4BD8', boxShadow: '0 0 10px #8B1CFF66' },
  theirs: { alignSelf: 'flex-start', backgroundColor: '#191530', borderColor: '#2F2955' },
  body: { color: '#FFFFFF', fontSize: 15, textAlign: 'right', lineHeight: 23 },
  meta: { flexDirection: 'row', alignItems: 'center', gap: 4, marginTop: 2 },
  time: { color: '#A7A3C2', fontSize: 11 },
  bar: { paddingHorizontal: 10, paddingVertical: 8 },
  pill: { flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: 56, borderRadius: 28, borderWidth: 1, borderColor: '#2F2955', backgroundColor: '#15112E', paddingLeft: 14, paddingRight: 6, paddingVertical: 4 },
  input: { flex: 1, maxHeight: 110, color: '#FFFFFF', fontSize: 15, textAlign: 'right' },
  send: { width: 46, height: 46, borderRadius: 23, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 12px #8B1CFF' },
});
REVO_EOF
cat > app/src/components/chats.ts <<'REVO_EOF'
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
REVO_EOF
cat > app/src/components/person-avatar.tsx <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { Image, View } from 'react-native';

export default function PersonAvatar({ url, size }: { url?: string | null; size: number }) {
  const round = { width: size, height: size, borderRadius: size / 2, borderWidth: 1.5, borderColor: '#8B1CFF' };
  return url
    ? <Image source={{ uri: url }} style={round} />
    : (
      <View style={[round, { alignItems: 'center', justifyContent: 'center', backgroundColor: '#15112E' }]}>
        <Ionicons name="person" size={size / 2} color="#A7A3C2" />
      </View>
    );
}
REVO_EOF
git add app/src
git rm -q revo-chat.sh
git commit -qm "direct messages, sign up page"
echo "✅ تم التحديث"
