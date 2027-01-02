#!/bin/bash
set -e
test -f app/src/components/reels-store.ts || { echo "❌ شغّل الأمر من مجلد revo-"; exit 1; }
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
  const shownReels = reels.filter((reel) => (section === 1 ? reel.user_id === me
    : section === 2 ? reel.reel_reposts.some((row) => row.user_id === me)
    : section === 3 && reel.reel_saves.some((row) => row.user_id === me)));
  const [viewing, setViewing] = useState<Post | null>(null);
  const lists = [
    mine,
    [],
    posts.filter((post) => post.reposts.some((row) => row.user_id === me)),
    posts.filter((post) => post.saves.some((row) => row.user_id === me)),
  ];
  const list = lists[section];
  const shown = list.find((post) => post.id === viewing?.id);

  useEffect(() => { if (tab === 'profile' && section > 0) loadReels(); }, [tab, section]);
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

        {list.length + shownReels.length > 0 ? (
          <View style={s.grid}>
            {list.map((post) => (
              <Pressable key={post.id} style={s.cell} onPress={() => setViewing(post)}>
                <Image source={{ uri: post.image_url }} style={s.thumb} />
              </Pressable>
            ))}
            {shownReels.map((reel) => (
              <Pressable key={reel.id} style={s.cell} onPress={() => openReel(reel.id)}>
                <Image source={{ uri: reel.cover_url ?? undefined }} style={[s.thumb, { backgroundColor: '#0D1421' }]} />
                <Ionicons name="play" size={18} color="#FFFFFF" style={{ position: 'absolute', bottom: 6, left: 6 }} />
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
import Overlays from '../components/overlays';
import PersonAvatar from '../components/person-avatar';
import { openComments, openUser, usePosts } from '../components/posts';
import { confirmRemoveReel, focusReel, loadReels, pickVideo, Reel, toggleReelLike, toggleReelRepost, toggleReelSave, useReels } from '../components/reels-store';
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
    if (reel.overlays?.length) setTime(currentTime);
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
  empty: { alignItems: 'center', justifyContent: 'center', backgroundColor: '#050B18' },
  emptyBox: { alignItems: 'center', gap: 8, padding: 30 },
  emptyTitle: { color: '#FFFFFF', fontSize: 17, fontWeight: '800' },
  muted: { color: '#A3ADC2', fontSize: 13 },
});
REVO_EOF
cat > 'app/src/components/comments.tsx' <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { useEffect, useState } from 'react';
import { ActivityIndicator, Alert, Image, KeyboardAvoidingView, Modal, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { supabase } from '../lib/supabase';
import { closeComments, setCommentCount, usePosts } from './posts';
import { setReelComments, useReels } from './reels-store';

type Comment = {
  id: string;
  user_id: string;
  body: string;
  profiles: { username: string | null; avatar_url: string | null } | null;
};

// نفس النافذة للمنشورات والريلز (الريل بيجي هيك: reel:رقمه)
function Sheet({ target }: { target: string }) {
  const isReel = target.startsWith('reel:');
  const postId = isReel ? target.slice(5) : target;
  const table = isReel ? 'reel_comments' : 'comments';
  const column = isReel ? 'reel_id' : 'post_id';
  const columns = `id, user_id, body, profiles!${table}_user_id_fkey(username, avatar_url)`;
  const { posts, me: postsMe } = usePosts();
  const { reels, me: reelsMe } = useReels();
  const me = isReel ? reelsMe : postsMe;
  const insets = useSafeAreaInsets();
  const [list, setList] = useState<Comment[]>([]);
  const [loading, setLoading] = useState(true);
  const [text, setText] = useState('');
  const [sending, setSending] = useState(false);
  const owner = (isReel ? reels : posts).find((p) => p.id === postId)?.user_id === me;

  function show(next: Comment[]) {
    setList(next);
    if (isReel) setReelComments(postId, next.length);
    else setCommentCount(postId, next.length);
  }

  async function load() {
    const { data, error } = await supabase.from(table).select(columns).eq(column, postId).order('created_at').limit(200);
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
      const { error } = await supabase.from(table).insert({ [column]: postId, body });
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
        const { error } = await supabase.from(table).delete().eq('id', id);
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
          {loading && <ActivityIndicator color="#1C73FF" />}
          {!loading && list.length === 0 && <Text style={s.none}>ما في تعليقات بعد، كون أول واحد 💜</Text>}
          {list.map((c) => (
            <View key={c.id} style={s.item}>
              {c.profiles?.avatar_url
                ? <Image source={{ uri: c.profiles.avatar_url }} style={s.avatar} />
                : <View style={s.avatar}><Ionicons name="person" size={16} color="#A3ADC2" /></View>}
              <View style={{ flex: 1 }}>
                <Text style={s.name}>{c.profiles?.username || 'مستخدم REVO'}</Text>
                <Text style={s.body}>{c.body}</Text>
              </View>
              {(c.user_id === me || owner) && (
                <Pressable onPress={() => remove(c.id)} hitSlop={10}>
                  <Ionicons name="trash-outline" size={18} color="#A3ADC2" />
                </Pressable>
              )}
            </View>
          ))}
        </ScrollView>
        <View style={s.bar}>
          <Pressable style={[s.send, !text.trim() && { opacity: 0.5 }]} onPress={send} disabled={sending} accessibilityLabel="send">
            {sending ? <ActivityIndicator color="#FFFFFF" /> : <Ionicons name="arrow-up" size={22} color="#FFFFFF" />}
          </Pressable>
          <TextInput style={s.input} placeholder="اكتب تعليق..." placeholderTextColor="#A3ADC2" value={text} onChangeText={setText} maxLength={500} multiline />
        </View>
      </View>
    </KeyboardAvoidingView>
  );
}

export default function Comments() {
  const { commenting } = usePosts();
  return (
    <Modal visible={!!commenting} transparent animationType="slide" onRequestClose={closeComments}>
      {commenting ? <Sheet key={commenting} target={commenting} /> : null}
    </Modal>
  );
}

const s = StyleSheet.create({
  back: { flex: 1, backgroundColor: 'rgba(0, 0, 0, 0.5)' },
  outside: { flex: 1 },
  sheet: { height: '70%', backgroundColor: '#0D1421', borderTopLeftRadius: 24, borderTopRightRadius: 24, borderTopWidth: 1.5, borderColor: '#1C73FF' },
  grip: { alignSelf: 'center', width: 40, height: 4, borderRadius: 2, backgroundColor: '#303F5C', marginTop: 10 },
  title: { color: '#FFFFFF', fontSize: 16, fontWeight: '800', textAlign: 'center', paddingVertical: 10 },
  list: { padding: 16, gap: 16 },
  none: { color: '#A3ADC2', textAlign: 'center', marginTop: 20 },
  item: { flexDirection: 'row-reverse', alignItems: 'flex-start', gap: 10 },
  avatar: { width: 34, height: 34, borderRadius: 17, borderWidth: 1.5, borderColor: '#1C73FF', alignItems: 'center', justifyContent: 'center' },
  name: { color: '#FFFFFF', fontSize: 13, fontWeight: '700', textAlign: 'right' },
  body: { color: '#E2E7F2', fontSize: 14, textAlign: 'right' },
  bar: { flexDirection: 'row', alignItems: 'flex-end', gap: 8, paddingHorizontal: 12, paddingTop: 8 },
  input: { flex: 1, maxHeight: 100, minHeight: 44, borderRadius: 22, borderWidth: 1, borderColor: '#2F6BFF', color: '#FFFFFF', paddingHorizontal: 16, textAlign: 'right' },
  send: { width: 44, height: 44, borderRadius: 22, backgroundColor: '#1C73FF', alignItems: 'center', justifyContent: 'center' },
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
    if (error) throw error;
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
REVO_EOF
cat > 'app/src/components/video-editor.tsx' <<'REVO_EOF'
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { useEventListener } from 'expo';
import { Image } from 'expo-image';
import { useVideoPlayer, VideoThumbnail, VideoView } from 'expo-video';
import { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, Alert, KeyboardAvoidingView, Modal, PanResponder, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Overlays, { Overlay } from './overlays';
import { closeDraft, Draft, Edit, publishReel, useReels } from './reels-store';
import { go } from './tabs-state';

const PPS = 27; // عرض الثانية بالخط الزمني
const BLUE = '#1C73FF';
const LIGHT = '#4FA3FF';
const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');
const clamp = (v: number, min: number, max: number) => Math.min(max, Math.max(min, v));
const clock = (t: number) => `${Math.floor(t / 60)}:${String(Math.floor(t % 60)).padStart(2, '0')}`;

const colors = ['#FFFFFF', '#000000', '#4FA3FF', '#FFD23F', '#FF3B6B', '#3DDC97', '#E04BFF'];
const sizes = [['صغير', 0.055], ['وسط', 0.08], ['كبير', 0.115]] as const;
const stickers = ['😂', '😍', '🔥', '❤️', '💙', '👏', '😎', '🥳', '😢', '😡', '👑', '✨', '⭐', '💯', '👍', '🙏', '🎉', '🎵', '📍', '⚡'];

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
    { past: [], now: { start: 0, end: draft.duration, speed: 1, muted: false, overlays: [] }, future: [] });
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
  const [selected, setSelected] = useState(0);
  const [writing, setWriting] = useState<{ id: number; text: string; color: string; size: number } | null>(null);
  const [picking, setPicking] = useState(false);
  const [stageWidth, setStageWidth] = useState(0);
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

  const chosen = edit.overlays.find((o) => o.id === selected);
  const change = (id: number, values: Partial<Overlay>) =>
    commit({ ...edit, overlays: edit.overlays.map((o) => (o.id === id ? { ...o, ...values } : o)) });

  function add(values: Pick<Overlay, 'text' | 'size' | 'color' | 'sticker'>) {
    if (edit.overlays.length >= 10) return Alert.alert('', 'الحد 10 نصوص وملصقات');
    const id = Date.now();
    commit({ ...edit, overlays: [...edit.overlays, { id, x: 0.5, y: 0.45, start: 0, end: duration, ...values }] });
    setSelected(id);
    setPanel(false);
  }

  function write(id = 0) {
    player.pause();
    const old = edit.overlays.find((o) => o.id === id);
    setWriting(old ? { id, text: old.text, color: old.color, size: old.size } : { id: 0, text: '', color: '#FFFFFF', size: 0.08 });
  }

  function finishWriting() {
    if (!writing) return;
    const { id, text, color, size } = writing;
    setWriting(null);
    if (!text.trim()) return;
    if (id) change(id, { text: text.trim(), color, size });
    else add({ text: text.trim(), color, size, sticker: false });
  }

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
    if (writing) return setWriting(null);
    if (picking) return setPicking(false);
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
            <Pressable style={[s.preview, { height: box, width: (box * 9) / 16 }]} onPress={toggle} onLayout={(e) => setStageWidth(e.nativeEvent.layout.width)}>
              <VideoView player={player} style={StyleSheet.absoluteFill} contentFit="contain" nativeControls={false} surfaceType="textureView" />
              <Overlays items={edit.overlays} time={time} width={stageWidth} height={(stageWidth * 16) / 9}
                selected={selected} onSelect={(id) => { setSelected(id); setPanel(false); }}
                onMove={(id, x, y) => { change(id, { x, y }); setSelected(id); }} />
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
          <Pressable style={s.lane} onPress={() => write()}>
            {chosen && <View pointerEvents="none" style={[s.span, { left: x + chosen.start * PPS, width: Math.max(4, (chosen.end - chosen.start) * PPS) }]} />}
            <Text style={s.laneText}>+   إضافة نص  T</Text>
          </Pressable>
          <View pointerEvents="none" style={[s.playhead, { left: width / 2 - 1 }]} />
        </View>

        {chosen && (
          <View style={s.panel}>
            {!chosen.sticker && <Pressable style={s.option} onPress={() => write(chosen.id)}><Text style={s.chipText}>تعديل</Text></Pressable>}
            <Pressable style={s.option} onPress={() => change(chosen.id, { start: Math.max(0, Math.min(time, chosen.end - 0.5)) })}>
              <Text style={s.chipText}>يبدأ هون</Text>
            </Pressable>
            <Pressable style={s.option} onPress={() => change(chosen.id, { end: Math.min(duration, Math.max(time, chosen.start + 0.5)) })}>
              <Text style={s.chipText}>ينتهي هون</Text>
            </Pressable>
            <Pressable style={s.option} accessibilityLabel="remove overlay" onPress={() => { commit({ ...edit, overlays: edit.overlays.filter((o) => o.id !== chosen.id) }); setSelected(0); }}>
              <Ionicons name="trash-outline" size={18} color="#FF6B81" />
            </Pressable>
            <Pressable style={[s.option, s.chipOn]} accessibilityLabel="unselect" onPress={() => setSelected(0)}>
              <Ionicons name="checkmark" size={18} color="#FFFFFF" />
            </Pressable>
          </View>
        )}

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
              <Pressable key={icon} style={s.tool} onPress={adjust ? () => { setSelected(0); setPanel(!panel); }
                : icon === 'format-letter-case' ? () => write()
                : icon === 'sticker-emoji' ? () => { player.pause(); setPicking(true); }
                : soon}>
                <View style={[s.toolIcon, adjust && panel && s.chipOn]}>
                  <MaterialCommunityIcons name={icon} size={24} color={adjust && panel ? '#FFFFFF' : LIGHT} />
                </View>
                <Text style={s.toolText}>{label}</Text>
              </Pressable>
            );
          })}
        </ScrollView>

        {writing && (
          <KeyboardAvoidingView behavior="padding" style={s.shade}>
            <View style={s.sheet}>
              <TextInput style={[s.input, { color: writing.color === '#000000' ? '#FFFFFF' : writing.color, textAlign: 'center', fontSize: 20 }]} autoFocus multiline maxLength={80}
                placeholder="اكتب..." placeholderTextColor="#A3ADC2" value={writing.text} onChangeText={(text) => setWriting({ ...writing, text })} />
              <View style={s.row}>
                {colors.map((color) => (
                  <Pressable key={color} accessibilityLabel={'color ' + color} onPress={() => setWriting({ ...writing, color })}
                    style={[s.dot, { backgroundColor: color }, writing.color === color && s.dotOn]} />
                ))}
              </View>
              <View style={s.row}>
                {sizes.map(([label, size]) => (
                  <Pressable key={label} style={[s.option, writing.size === size && s.chipOn]} onPress={() => setWriting({ ...writing, size })}>
                    <Text style={s.chipText}>{label}</Text>
                  </Pressable>
                ))}
              </View>
              <Pressable style={s.publish} onPress={finishWriting}><Text style={s.publishText}>تم</Text></Pressable>
            </View>
          </KeyboardAvoidingView>
        )}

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
  option: { height: 34, minWidth: 44, paddingHorizontal: 12, borderRadius: 17, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  span: { position: 'absolute', top: 2, bottom: 2, borderRadius: 6, backgroundColor: 'rgba(28, 115, 255, 0.4)' },
  row: { flexDirection: 'row', justifyContent: 'center', gap: 10 },
  dot: { width: 30, height: 30, borderRadius: 15, borderWidth: 1.5, borderColor: '#2B3B5C' },
  dotOn: { borderWidth: 3, borderColor: '#4FA3FF' },
  stickers: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'center', gap: 14 },
  sticker: { fontSize: 38 },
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
cat > 'app/src/components/overlays.tsx' <<'REVO_EOF'
import { useEffect, useRef, useState } from 'react';
import { PanResponder, StyleSheet, Text, View } from 'react-native';

// نص أو ملصق فوق الفيديو. المكان والحجم نسبة من عرض وطول الفيديو
export type Overlay = { id: number; text: string; x: number; y: number; size: number; color: string; sticker: boolean; start: number; end: number };

type Props = {
  items: Overlay[];
  time: number;
  width: number;
  height: number;
  selected?: number;
  onMove?: (id: number, x: number, y: number) => void;
  onSelect?: (id: number) => void;
};

const clamp = (v: number) => Math.min(0.97, Math.max(0.03, v));

function Item({ item, width, height, selected, onMove, onSelect }: Omit<Props, 'items' | 'time' | 'selected'> & { item: Overlay; selected: boolean }) {
  const [drag, setDrag] = useState({ x: 0, y: 0 });
  const live = useRef({ item, width, height, onMove, onSelect });
  useEffect(() => { live.current = { item, width, height, onMove, onSelect }; });
  const [pan] = useState(() => PanResponder.create({
    onStartShouldSetPanResponder: () => true,
    onPanResponderTerminationRequest: () => false,
    onPanResponderMove: (_, g) => setDrag({ x: g.dx, y: g.dy }),
    onPanResponderRelease: (_, g) => {
      const now = live.current;
      setDrag({ x: 0, y: 0 });
      if (Math.abs(g.dx) + Math.abs(g.dy) < 6) return now.onSelect?.(now.item.id);
      now.onMove?.(now.item.id, clamp(now.item.x + g.dx / now.width), clamp(now.item.y + g.dy / now.height));
    },
  }));
  const font = item.size * width;

  return (
    <View pointerEvents="box-none" style={[s.row, { width, left: item.x * width - width / 2 + drag.x, top: item.y * height - font * 0.7 + drag.y }]}>
      <View {...(onMove ? pan.panHandlers : {})} pointerEvents={onMove ? 'auto' : 'none'} style={[s.box, selected && s.selected]}>
        <Text style={[s.text, { fontSize: font, lineHeight: font * 1.35, color: item.color }, !item.sticker && s.shadow]}>{item.text}</Text>
      </View>
    </View>
  );
}

export default function Overlays({ items, time, width, height, selected, onMove, onSelect }: Props) {
  if (!width || !Array.isArray(items)) return null;
  return (
    <View pointerEvents="box-none" style={StyleSheet.absoluteFill}>
      {items.filter((o) => o.id === selected || (time >= o.start && time <= o.end + 0.05)).map((o) => (
        <Item key={o.id} item={o} width={width} height={height} selected={o.id === selected} onMove={onMove} onSelect={onSelect} />
      ))}
    </View>
  );
}

const s = StyleSheet.create({
  row: { position: 'absolute', alignItems: 'center', direction: 'ltr' },
  box: { maxWidth: '92%', paddingHorizontal: 4, borderWidth: 1, borderColor: 'transparent', borderRadius: 8 },
  selected: { borderColor: '#4FA3FF', borderStyle: 'dashed' },
  text: { fontWeight: '800', textAlign: 'center' },
  shadow: { textShadowColor: 'rgba(0,0,0,0.85)', textShadowRadius: 6, textShadowOffset: { width: 0, height: 1 } },
});
REVO_EOF
git add app/src
git rm -q --ignore-unmatch revo-reels-2.sh
git commit -qm "reels: comments, save, repost, text and stickers"
echo "✅ تم التحديث"
