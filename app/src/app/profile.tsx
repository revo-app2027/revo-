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
