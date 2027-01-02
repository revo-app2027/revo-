#!/bin/bash
set -e
test -d app/src || { echo "❌ شغّل الأمر من مجلد revo-"; exit 1; }
echo "⏳ عم نزل أدوات الفيديو..."
(cd app && npm install expo-video@~58.0.14 expo-file-system@~58.0.18 expo-image-manipulator@~58.0.16)
cat > 'app/src/app/_layout.tsx' <<'REVO_EOF'
import { Session } from '@supabase/supabase-js';
import { useEffect, useState } from 'react';
import { BackHandler, StyleSheet, View } from 'react-native';
import Chat from '../components/chat';
import { clearChats, watchMessages } from '../components/chats';
import Comments from '../components/comments';
import Login from '../components/login';
import { clearReels } from '../components/reels-store';
import VideoEditor from '../components/video-editor';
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
      if (event === 'SIGNED_OUT') { go('index'); clearPosts(); clearChats(); clearStories(); clearReels(); }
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
      <VideoEditor />
    </View>
  );
}

const s = StyleSheet.create({
  app: { flex: 1, backgroundColor: '#050B18' },
  page: { flex: 1 },
  hidden: { display: 'none' },
});
REVO_EOF
cat > 'app/src/app/profile.tsx' <<'REVO_EOF'
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { LinearGradient } from 'expo-linear-gradient';
import { ReactNode, useEffect, useState } from 'react';
import { Alert, Image, ImageSourcePropType, Modal, Pressable, ScrollView, Share, StyleProp, StyleSheet, Text, TextInput, View, ViewStyle } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Avatar from '../components/avatar';
import Header from '../components/header';
import { confirmRemove, openNewPost, Post, toggleRepost, toggleSave, usePosts } from '../components/posts';
import { ratio } from '../components/ratio';
import { focusReel, loadReels, useReels } from '../components/reels-store';
import { go, useTab } from '../components/tabs-state';
import { img } from '../components/icons';
import { supabase } from '../lib/supabase';


const glow = ['#4FA3FF', '#1C73FF', '#4BC3FF'] as const;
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
  const { reels } = useReels();
  const myReels = reels.filter((reel) => reel.user_id === me);
  const [viewing, setViewing] = useState<Post | null>(null);
  const lists = [
    mine,
    [],
    posts.filter((post) => post.reposts.some((row) => row.user_id === me)),
    posts.filter((post) => post.saves.some((row) => row.user_id === me)),
  ];
  const list = lists[section];
  const shown = list.find((post) => post.id === viewing?.id);

  useEffect(() => { if (tab === 'profile' && section === 1) loadReels(); }, [tab, section]);
  const openReel = (id: string) => { focusReel(id); go('reels'); };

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
          <TextInput key={key} style={s.input} placeholder={label} placeholderTextColor="#A3ADC2"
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
              <Pic uri={uri} size={22} color={i === section ? '#6BA4FF' : '#A3ADC2'} />
              <Text style={[s.muted, s.sectionText, i === section && { color: '#FFFFFF' }]}>{label}</Text>
              <View style={[s.underline, i === section && s.underlineOn]} />
            </Pressable>
          ))}
        </View>

        {section === 1 && myReels.length > 0 ? (
          <View style={s.grid}>
            {myReels.map((reel) => (
              <Pressable key={reel.id} style={[s.cell, { aspectRatio: 9 / 16 }]} onPress={() => openReel(reel.id)}>
                <Image source={{ uri: reel.cover_url ?? undefined }} style={[s.thumb, { backgroundColor: '#0D1421' }]} />
                <Ionicons name="play" size={18} color="#FFFFFF" style={{ position: 'absolute', bottom: 6, left: 6 }} />
              </Pressable>
            ))}
          </View>
        ) : list.length > 0 ? (
          <View style={s.grid}>
            {list.map((post) => (
              <Pressable key={post.id} style={s.cell} onPress={() => setViewing(post)}>
                <Image source={{ uri: post.image_url }} style={s.thumb} />
              </Pressable>
            ))}
          </View>
        ) : (
          <Pressable style={s.empty} onPress={section === 0 ? openNewPost : section === 1 ? () => go('reels') : soon}>
            <Pic uri={img.camera} size={52} color="#6BA4FF" />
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
  screen: { flex: 1, backgroundColor: '#050B18' },
  center: { alignItems: 'center' },
  plusBox: { borderWidth: 2, borderColor: '#FFFFFF', borderRadius: 8, padding: 2 },
  header: { flexDirection: 'row-reverse', alignItems: 'center', gap: 14, paddingHorizontal: 16, paddingTop: 14 },
  info: { flex: 1, alignItems: 'flex-end' },
  nameRow: { flexDirection: 'row-reverse', alignItems: 'center', gap: 6 },
  name: { color: '#FFFFFF', fontSize: 19, fontWeight: '800' },
  handle: { color: '#A3ADC2', fontSize: 13 },
  counts: { flexDirection: 'row-reverse', gap: 22 },
  count: { color: '#FFFFFF', fontSize: 17, fontWeight: '800' },
  muted: { color: '#A3ADC2', fontSize: 12 },
  bio: { color: '#FFFFFF', fontSize: 12.5, textAlign: 'right', paddingHorizontal: 16, paddingVertical: 10 },
  buttons: { flexDirection: 'row-reverse', gap: 8, paddingHorizontal: 16 },
  border: { borderRadius: 13, padding: 1.5, boxShadow: '0 0 10px #1C73FF77' },
  button: { height: 46, borderRadius: 12, paddingHorizontal: 10, backgroundColor: '#0D1421', alignItems: 'center', justifyContent: 'center' },
  buttonText: { color: '#FFFFFF', fontSize: 12, fontWeight: '600' },
  input: { marginHorizontal: 16, marginTop: 10, backgroundColor: '#0D1421', color: '#FFFFFF', borderRadius: 14, borderWidth: 1, borderColor: '#2F6BFF', paddingHorizontal: 14, paddingVertical: 10, textAlign: 'right' },
  stories: { flexDirection: 'row-reverse', justifyContent: 'space-around', paddingVertical: 12, paddingHorizontal: 8, borderBottomWidth: 1, borderColor: '#1B2435' },
  newStory: { width: 54, height: 54, borderRadius: 27, borderWidth: 2, borderColor: '#303F5C', backgroundColor: '#0D1421', alignItems: 'center', justifyContent: 'center' },
  storyText: { color: '#FFFFFF', fontSize: 10 },
  sections: { flexDirection: 'row-reverse' },
  section: { flex: 1, alignItems: 'center', paddingTop: 8 },
  sectionText: { fontSize: 10 },
  line: { position: 'absolute', left: 0, right: 0, bottom: 1, height: 1, backgroundColor: '#354564' },
  underline: { height: 3, alignSelf: 'stretch', marginTop: 4, borderRadius: 2 },
  underlineOn: { backgroundColor: '#6BA4FF', boxShadow: '0 0 8px #6BA4FF' },
  empty: { margin: 16, minHeight: 190, alignItems: 'center', justifyContent: 'center', gap: 6, borderRadius: 16, borderWidth: 1, borderStyle: 'dashed', borderColor: '#303F5C', backgroundColor: '#0D1421' },
  grid: { flexDirection: 'row-reverse', flexWrap: 'wrap', paddingTop: 2 },
  cell: { width: '33.33%', aspectRatio: 1, padding: 1 },
  thumb: { width: '100%', height: '100%' },
  viewer: { flex: 1, backgroundColor: 'rgba(5, 11, 24, 0.97)', justifyContent: 'center', padding: 20, gap: 16 },
  close: { position: 'absolute', top: 48, left: 20 },
  big: { width: '100%', maxHeight: '65%', borderRadius: 18 },
  viewerText: { color: '#FFFFFF', fontSize: 14, textAlign: 'right' },
  delete: { flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'center', gap: 8, height: 50, borderRadius: 14, borderWidth: 1.5, borderColor: '#FF6B81' },
  deleteText: { color: '#FF6B81', fontSize: 15, fontWeight: '600' },
  emptyTitle: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
});
REVO_EOF
cat > 'app/src/app/reels.tsx' <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { useEventListener } from 'expo';
import { Image } from 'expo-image';
import { useVideoPlayer, VideoView } from 'expo-video';
import { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, FlatList, Pressable, Share, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import PersonAvatar from '../components/person-avatar';
import { openUser, usePosts } from '../components/posts';
import { confirmRemoveReel, focusReel, loadReels, pickVideo, Reel, toggleReelLike, useReels } from '../components/reels-store';
import { useTab } from '../components/tabs-state';

// الفيديو الظاهر بس هو اللي بيشتغل
function Player({ reel }: { reel: Reel }) {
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
  useEventListener(player, 'timeUpdate', ({ currentTime }) => { if (currentTime >= reel.trim_end - 0.03) restart(); });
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
  const [index, setIndex] = useState(0);
  const list = useRef<FlatList<Reel>>(null);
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
    <View style={s.screen} onLayout={(e) => { const h = e.nativeEvent.layout.height; if (h) setHeight(h); }}>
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
                : <Pressable style={s.emptyBox} onPress={pickVideo}>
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
                {item.cover_url && <Image source={{ uri: item.cover_url }} style={StyleSheet.absoluteFill} contentFit="contain" />}
                {visible && i === index && <Player reel={item} />}

                <View style={s.side}>
                  <Pressable style={s.action} onPress={() => toggleReelLike(item)} accessibilityLabel="like">
                    <Ionicons name={liked ? 'heart' : 'heart-outline'} size={34} color={liked ? '#FF3B6B' : '#FFFFFF'} />
                    <Text style={s.count}>{item.reel_likes.length}</Text>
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
                  {item.caption ? <Text style={s.caption} numberOfLines={3}>{item.caption}</Text> : null}
                </View>
              </View>
            );
          }}
        />
      )}
      <View style={[s.header, { top: insets.top + 8 }]} pointerEvents="box-none">
        <Text style={s.title}>ريلز</Text>
        <Pressable style={s.plus} onPress={pickVideo} accessibilityLabel="new reel">
          <Ionicons name="add" size={26} color="#FFFFFF" />
        </Pressable>
      </View>
    </View>
  );
}

const shadow = { textShadowColor: 'rgba(0,0,0,0.8)', textShadowRadius: 6 };
const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#050B18' },
  middle: { position: 'absolute', alignSelf: 'center', top: '45%' },
  header: { position: 'absolute', left: 16, right: 16, flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'space-between', direction: 'ltr' },
  title: { color: '#FFFFFF', fontSize: 24, fontWeight: '800', ...shadow },
  plus: { width: 40, height: 40, borderRadius: 20, backgroundColor: 'rgba(13,20,33,0.7)', borderWidth: 1.5, borderColor: '#1C73FF', alignItems: 'center', justifyContent: 'center' },
  side: { position: 'absolute', left: 12, bottom: 24, gap: 20 },
  action: { alignItems: 'center' },
  count: { color: '#FFFFFF', fontSize: 13, fontWeight: '700', ...shadow },
  info: { position: 'absolute', right: 14, left: 68, bottom: 20, gap: 8, alignItems: 'flex-end' },
  who: { flexDirection: 'row-reverse', alignItems: 'center', gap: 10 },
  name: { color: '#FFFFFF', fontSize: 15, fontWeight: '800', ...shadow },
  caption: { color: '#FFFFFF', fontSize: 13.5, textAlign: 'right', ...shadow },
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
  reel_likes: { user_id: string }[];
};
export type Draft = { uri: string; duration: number; mime: string };
export type Edit = { start: number; end: number; speed: number; muted: boolean };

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
    .select('id, user_id, video_url, cover_url, caption, duration, trim_start, trim_end, speed, muted, profiles!reels_user_id_fkey(username, avatar_url), reel_likes(user_id)')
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
    duration, trim_start: edit.start, trim_end: edit.end, speed: edit.speed, muted: edit.muted,
  });
  if (error) {
    await bucket.remove(uploaded);
    throw error;
  }
  await loadReels();
}

const busy = new Set<string>();

export async function toggleReelLike(reel: Reel) {
  const me = state.me;
  if (!me || busy.has(reel.id)) return;
  busy.add(reel.id);
  const on = reel.reel_likes.some((row) => row.user_id === me);
  const apply = (value: boolean) => set({
    reels: state.reels.map((r) => (r.id === reel.id
      ? { ...r, reel_likes: [...r.reel_likes.filter((row) => row.user_id !== me), ...(value ? [{ user_id: me }] : [])] }
      : r)),
  });
  apply(!on);
  try {
    const profile = await supabase.from('profiles').upsert({ id: me });
    if (profile.error) throw profile.error;
    const { error } = on
      ? await supabase.from('reel_likes').delete().eq('reel_id', reel.id).eq('user_id', me)
      : await supabase.from('reel_likes').insert({ reel_id: reel.id });
    if (error) throw error;
  } catch (e: any) {
    apply(on);
    Alert.alert('خطأ', e.message);
  } finally {
    busy.delete(reel.id);
  }
}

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
REVO_EOF
cat > 'app/src/components/video-editor.tsx' <<'REVO_EOF'
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { useEventListener } from 'expo';
import { Image } from 'expo-image';
import { useVideoPlayer, VideoThumbnail, VideoView } from 'expo-video';
import { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, Alert, KeyboardAvoidingView, Modal, PanResponder, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { closeDraft, Draft, Edit, publishReel, useReels } from './reels-store';
import { go } from './tabs-state';

const PPS = 27; // عرض الثانية بالخط الزمني
const BLUE = '#1C73FF';
const LIGHT = '#4FA3FF';
const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');
const clamp = (v: number, min: number, max: number) => Math.min(max, Math.max(min, v));
const clock = (t: number) => `${Math.floor(t / 60)}:${String(Math.floor(t % 60)).padStart(2, '0')}`;

const tools = [
  ['مؤثرات\nصوتية', 'music'], ['نص', 'format-letter-case'], ['صوت', 'microphone-outline'], ['الشروح', 'closed-caption-outline'],
  ['تراكيب', 'dice-multiple-outline'], ['ملصقات', 'sticker-emoji'], ['تأثيرات', 'auto-fix'], ['الفلاتر', 'circle-multiple-outline'], ['تعديلات', 'tune-variant'],
] as const;

export default function VideoEditor() {
  const { draft } = useReels();
  return draft ? <Editor key={draft.uri} draft={draft} /> : null;
}

function Editor({ draft }: { draft: Draft }) {
  const [duration, setDuration] = useState(draft.duration);
  const [history, setHistory] = useState<{ past: Edit[]; now: Edit; future: Edit[] }>(
    { past: [], now: { start: 0, end: draft.duration, speed: 1, muted: false }, future: [] });
  const [dragging, setDragging] = useState<{ edit: Edit; at: number } | null>(null);
  const [time, setTime] = useState(0);
  const [playing, setPlaying] = useState(true);
  const [frames, setFrames] = useState<VideoThumbnail[]>([]);
  const [width, setWidth] = useState(0);
  const [box, setBox] = useState(0);
  const [panel, setPanel] = useState(false);
  const [sharing, setSharing] = useState(false);
  const [caption, setCaption] = useState('');
  const [busy, setBusy] = useState(false);
  const edit = dragging?.edit ?? history.now;

  const player = useVideoPlayer(draft.uri, (p) => {
    p.timeUpdateEventInterval = 0.05;
    p.play();
  });

  const seek = (t: number) => { player.currentTime = t; setTime(t); };

  useEventListener(player, 'playingChange', ({ isPlaying }) => setPlaying(isPlaying));
  useEventListener(player, 'timeUpdate', ({ currentTime }) => {
    if (dragging) return;
    if (player.playing && edit.end && currentTime >= edit.end - 0.03) { player.currentTime = edit.start; player.play(); }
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
    player.muted = edit.muted;
    player.playbackRate = edit.speed;
  }, [player, edit.muted, edit.speed]);

  const commit = (next: Edit) => setHistory((h) => ({ past: [...h.past, h.now], now: next, future: [] }));
  const undo = () => setHistory((h) => (h.past.length ? { past: h.past.slice(0, -1), now: h.past[h.past.length - 1], future: [h.now, ...h.future] } : h));
  const redo = () => setHistory((h) => (h.future.length ? { past: [...h.past, h.now], now: h.future[0], future: h.future.slice(1) } : h));

  function toggle() {
    if (playing) return player.pause();
    if (time < edit.start || time >= edit.end - 0.1) seek(edit.start);
    player.play();
  }

  // أحدث القيم لأوامر السحب
  const live = useRef({ time, edit, duration, player, commit });
  useEffect(() => { live.current = { time, edit, duration, player, commit }; });

  const [scrub] = useState(() => {
    let from = 0;
    return PanResponder.create({
      onStartShouldSetPanResponder: () => true,
      onPanResponderTerminationRequest: () => false,
      onPanResponderGrant: () => { from = live.current.time; live.current.player.pause(); },
      onPanResponderMove: (_, g) => {
        const t = clamp(from - g.dx / PPS, 0, live.current.duration);
        live.current.player.currentTime = t;
        setTime(t);
      },
    });
  });

  const [handles] = useState(() => (['start', 'end'] as const).map((side) => {
    let first: Edit;
    let next: Edit;
    return PanResponder.create({
      onStartShouldSetPanResponder: () => true,
      onPanResponderTerminationRequest: () => false,
      onPanResponderGrant: () => {
        first = next = live.current.edit;
        live.current.player.pause();
        setDragging({ edit: first, at: live.current.time });
      },
      onPanResponderMove: (_, g) => {
        const value = side === 'start'
          ? clamp(first.start + g.dx / PPS, 0, first.end - 1)
          : clamp(first.end + g.dx / PPS, first.start + 1, live.current.duration);
        next = { ...first, [side]: value };
        live.current.player.currentTime = value;
        setDragging((d) => d && { ...d, edit: next });
      },
      onPanResponderRelease: () => {
        setDragging(null);
        if (next[side] !== first[side]) live.current.commit(next);
        live.current.player.currentTime = next[side];
        setTime(next[side]);
      },
    });
  }));

  const leave = () => {
    if (busy) return;
    if (sharing) return setSharing(false);
    Alert.alert('تجاهل الفيديو؟', 'رح تخسر التعديلات', [
      { text: 'متابعة التعديل', style: 'cancel' },
      { text: 'تجاهل', style: 'destructive', onPress: closeDraft },
    ]);
  };

  async function send() {
    setBusy(true);
    player.pause();
    try {
      const index = duration ? Math.floor((edit.start / duration) * frames.length) : 0;
      await publishReel(draft, edit, duration, caption, frames[index] ?? null);
      closeDraft();
      go('reels');
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
      setBusy(false);
    }
  }

  const head = dragging?.at ?? time;
  const x = width / 2 - head * PPS; // موضع بداية الفيديو على الشاشة
  const total = duration * PPS;
  const marks = Array.from({ length: Math.floor(duration) + 4 }, (_, i) => i);

  return (
    <Modal visible animationType="slide" onRequestClose={leave}>
      <SafeAreaView style={s.screen}>
        <View style={s.top}>
          <Pressable style={s.round} onPress={leave} accessibilityLabel="back">
            <Ionicons name="arrow-forward" size={24} color="#FFFFFF" />
          </Pressable>
          <Text style={s.title}>✨ REVO | محرر الفيديو</Text>
          <Pressable style={s.round} onPress={() => { player.pause(); setSharing(true); }} accessibilityLabel="done">
            <Ionicons name="checkmark" size={26} color="#FFFFFF" />
          </Pressable>
        </View>

        <View style={s.stage} onLayout={(e) => setBox(e.nativeEvent.layout.height)}>
          {box > 0 && (
            <Pressable style={[s.preview, { height: box, width: (box * 9) / 16 }]} onPress={toggle}>
              <VideoView player={player} style={StyleSheet.absoluteFill} contentFit="contain" nativeControls={false} surfaceType="textureView" />
            </Pressable>
          )}
        </View>
        <Text style={s.clock}>
          {clock(clamp(time - edit.start, 0, edit.end - edit.start))}
          <Text style={s.dim}> / {clock(edit.end - edit.start)}</Text>
        </Text>

        <View style={s.controls}>
          <View style={s.history}>
            <Pressable style={[s.small, !history.past.length && s.off]} onPress={undo} accessibilityLabel="undo">
              <Ionicons name="arrow-undo" size={20} color="#FFFFFF" />
            </Pressable>
            <Pressable style={[s.small, !history.future.length && s.off]} onPress={redo} accessibilityLabel="redo">
              <Ionicons name="arrow-redo" size={20} color="#FFFFFF" />
            </Pressable>
          </View>
          <Pressable style={s.play} onPress={toggle} accessibilityLabel="play">
            <Ionicons name={playing ? 'pause' : 'play'} size={24} color="#FFFFFF" />
          </Pressable>
        </View>

        <View style={s.timeline} onLayout={(e) => setWidth(e.nativeEvent.layout.width)} {...scrub.panHandlers}>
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
            {handles.map((handle, i) => (
              <View key={i} {...handle.panHandlers} accessibilityLabel={i ? 'trim end' : 'trim start'}
                style={[s.grab, { left: x + (i ? edit.end : edit.start) * PPS - (i ? 8 : 28) }]}>
                <View style={[s.handle, { alignSelf: i ? 'flex-start' : 'flex-end' }]}><View style={s.grip} /></View>
              </View>
            ))}
            <Pressable style={s.add} onPress={soon} accessibilityLabel="add clip">
              <Ionicons name="add" size={22} color="#FFFFFF" />
            </Pressable>
          </View>
          <Pressable style={s.lane} onPress={soon}>
            <Text style={s.laneText}>+   إضافة مقطع صوتي  ♫</Text>
          </Pressable>
          <Pressable style={s.lane} onPress={soon}>
            <Text style={s.laneText}>+   إضافة نص  T</Text>
          </Pressable>
          <View pointerEvents="none" style={[s.playhead, { left: width / 2 - 1 }]} />
        </View>

        {panel && (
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

        <ScrollView horizontal style={s.toolbar} contentContainerStyle={s.tools} showsHorizontalScrollIndicator={false}>
          {tools.map(([label, icon], i) => {
            const adjust = i === tools.length - 1;
            return (
              <Pressable key={icon} style={s.tool} onPress={adjust ? () => setPanel(!panel) : soon}>
                <View style={[s.toolIcon, adjust && panel && s.chipOn]}>
                  <MaterialCommunityIcons name={icon} size={24} color={adjust && panel ? '#FFFFFF' : LIGHT} />
                </View>
                <Text style={s.toolText}>{label}</Text>
              </Pressable>
            );
          })}
        </ScrollView>

        {sharing && (
          <KeyboardAvoidingView behavior="padding" style={s.shade}>
            <View style={s.sheet}>
              <Text style={s.title}>نشر الريل</Text>
              <TextInput style={s.input} placeholder="اكتب وصف..." placeholderTextColor="#A3ADC2" multiline maxLength={500} value={caption} onChangeText={setCaption} editable={!busy} />
              <Pressable style={s.publish} onPress={send} disabled={busy}>
                {busy ? <ActivityIndicator color="#FFFFFF" /> : <Text style={s.publishText}>نشر</Text>}
              </Pressable>
              {busy
                ? <Text style={s.note}>عم يترفع الفيديو... لا تسكر التطبيق</Text>
                : <Pressable onPress={() => setSharing(false)}><Text style={s.note}>رجوع للتعديل</Text></Pressable>}
            </View>
          </KeyboardAvoidingView>
        )}
      </SafeAreaView>
    </Modal>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#050B18', direction: 'ltr' },
  top: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 18, paddingVertical: 8 },
  round: { width: 42, height: 42, borderRadius: 21, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 10px #1C73FF55' },
  title: { color: '#FFFFFF', fontSize: 18, fontWeight: '800', textAlign: 'center' },
  stage: { flex: 1, alignItems: 'center', marginVertical: 4 },
  preview: { borderRadius: 16, borderWidth: 1.5, borderColor: BLUE, overflow: 'hidden', backgroundColor: '#000000', boxShadow: '0 0 16px #1C73FF88' },
  clock: { color: '#FFFFFF', fontSize: 13, textAlign: 'center', marginTop: 4 },
  dim: { color: '#7C879F' },
  controls: { height: 48, alignItems: 'center', justifyContent: 'center' },
  history: { position: 'absolute', left: 18, flexDirection: 'row', gap: 8 },
  small: { width: 36, height: 36, borderRadius: 18, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  off: { opacity: 0.35 },
  play: { width: 40, height: 40, borderRadius: 20, borderWidth: 1.5, borderColor: BLUE, backgroundColor: '#101A2E', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 10px #1C73FF77' },
  timeline: { borderTopWidth: 1, borderColor: '#1B2435', overflow: 'hidden' },
  ruler: { height: 24 },
  mark: { position: 'absolute', top: 5, width: 32, textAlign: 'center', color: '#7C879F', fontSize: 11 },
  track: { height: 50, backgroundColor: '#0D1421', justifyContent: 'center' },
  strip: { position: 'absolute', top: 2, height: 46, flexDirection: 'row', overflow: 'hidden', backgroundColor: '#17233C' },
  cut: { position: 'absolute', top: 0, bottom: 0, backgroundColor: 'rgba(5, 11, 24, 0.75)' },
  selection: { position: 'absolute', top: 0, height: 50, borderWidth: 2, borderColor: BLUE, borderRadius: 8 },
  grab: { position: 'absolute', top: 0, height: 50, width: 36, justifyContent: 'center', paddingHorizontal: 8 },
  handle: { width: 16, height: 30, borderRadius: 5, backgroundColor: BLUE, alignItems: 'center', justifyContent: 'center' },
  grip: { width: 2, height: 12, backgroundColor: '#FFFFFF' },
  add: { position: 'absolute', right: 10, width: 34, height: 34, borderRadius: 8, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  lane: { height: 34, marginTop: 6, backgroundColor: '#0D1421', borderTopWidth: 1, borderBottomWidth: 1, borderColor: '#1B2435', alignItems: 'center', justifyContent: 'center' },
  laneText: { color: LIGHT, fontSize: 13 },
  playhead: { position: 'absolute', top: 18, bottom: 0, width: 2, backgroundColor: '#FFFFFF' },
  panel: { flexDirection: 'row', justifyContent: 'center', gap: 10, paddingTop: 8 },
  chip: { minWidth: 52, height: 34, borderRadius: 17, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  chipOn: { backgroundColor: BLUE, borderColor: LIGHT },
  chipText: { color: '#FFFFFF', fontSize: 13, fontWeight: '700' },
  toolbar: { flexGrow: 0, marginTop: 8 },
  tools: { paddingHorizontal: 12, gap: 8 },
  tool: { width: 52, alignItems: 'center', gap: 4 },
  toolIcon: { width: 48, height: 48, borderRadius: 14, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  toolText: { color: '#FFFFFF', fontSize: 10.5, textAlign: 'center' },
  shade: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, justifyContent: 'flex-end', backgroundColor: 'rgba(0, 0, 0, 0.55)' },
  sheet: { backgroundColor: '#0D1421', borderTopLeftRadius: 24, borderTopRightRadius: 24, borderTopWidth: 1.5, borderColor: BLUE, padding: 18, gap: 12 },
  input: { minHeight: 80, backgroundColor: '#050B18', color: '#FFFFFF', borderRadius: 14, borderWidth: 1, borderColor: '#2B3B5C', padding: 14, textAlign: 'right', textAlignVertical: 'top' },
  publish: { height: 50, borderRadius: 14, backgroundColor: BLUE, alignItems: 'center', justifyContent: 'center' },
  publishText: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
  note: { color: '#A3ADC2', fontSize: 12.5, textAlign: 'center' },
});
REVO_EOF
git add app/src app/package.json app/package-lock.json
git rm -q --ignore-unmatch revo-reels.sh
git commit -qm "reels: feed and video editor (trim, speed, mute)"
echo "✅ تم التحديث"
