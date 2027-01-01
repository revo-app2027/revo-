#!/bin/bash
set -e
cd "$(dirname "$0")"
cat > 'app/src/components/avatar.tsx' <<'REVO_EOF'
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import * as ImagePicker from 'expo-image-picker';
import { LinearGradient } from 'expo-linear-gradient';
import { useEffect, useState } from 'react';
import { Alert, Image, Modal, Pressable, StyleSheet, Text, View } from 'react-native';
import { supabase } from '../lib/supabase';

export default function Avatar() {
  const [url, setUrl] = useState('');
  const [open, setOpen] = useState(false);

  useEffect(() => {
    (async () => {
      const { data: auth } = await supabase.auth.getUser();
      if (!auth.user) return;
      const { data } = await supabase.from('profiles').select('avatar_url').eq('id', auth.user.id).maybeSingle();
      setUrl(data?.avatar_url ?? '');
    })();
  }, []);

  async function pick() {
    const result = await ImagePicker.launchImageLibraryAsync({ mediaTypes: ['images'], allowsEditing: true, aspect: [1, 1], quality: 0.5, base64: true });
    if (result.canceled) return;
    try {
      const image = result.assets[0];
      const { data: auth } = await supabase.auth.getUser();
      const id = auth.user!.id;
      const path = `${id}/${Date.now()}.jpg`;
      const file = Uint8Array.from(atob(image.base64!), (c) => c.charCodeAt(0));
      const bucket = supabase.storage.from('avatars');
      const up = await bucket.upload(path, file, { contentType: image.mimeType ?? 'image/jpeg' });
      if (up.error) throw up.error;
      const link = bucket.getPublicUrl(path).data.publicUrl;
      const { error } = await supabase.from('profiles').upsert({ id, avatar_url: link });
      if (error) throw error;
      setUrl(link);
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    }
  }

  async function remove() {
    try {
      const { data: auth } = await supabase.auth.getUser();
      const id = auth.user!.id;
      const { error } = await supabase.from('profiles').update({ avatar_url: null }).eq('id', id);
      if (error) throw error;
      // حذف الملف نفسه من التخزين
      const path = url.split('/avatars/')[1];
      if (path) await supabase.storage.from('avatars').remove([path]);
      setUrl('');
      setOpen(false);
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    }
  }

  const confirmRemove = () => Alert.alert('حذف الصورة', 'متأكد بدك تحذف صورتك؟', [
    { text: 'إلغاء', style: 'cancel' },
    { text: 'حذف', style: 'destructive', onPress: remove },
  ]);

  return (
    <>
    <Modal visible={open} transparent animationType="fade" onRequestClose={() => setOpen(false)}>
      <View style={s.viewer}>
        <Pressable style={s.close} onPress={() => setOpen(false)} hitSlop={12} accessibilityLabel="close">
          <Ionicons name="close" size={30} color="#FFFFFF" />
        </Pressable>
        {url
          ? <Image source={{ uri: url }} style={s.big} resizeMode="cover" />
          : <MaterialCommunityIcons name="crown" size={120} color="#F5B942" />}
        <View style={s.actions}>
          <Pressable style={s.change} onPress={pick}>
            <Ionicons name="images-outline" size={20} color="#FFFFFF" />
            <Text style={s.actionText}>{url ? 'تبديل الصورة' : 'إضافة صورة'}</Text>
          </Pressable>
          {url !== '' && (
            <Pressable style={s.delete} onPress={confirmRemove}>
              <Ionicons name="trash-outline" size={20} color="#FF6B81" />
              <Text style={[s.actionText, { color: '#FF6B81' }]}>حذف الصورة</Text>
            </Pressable>
          )}
        </View>
      </View>
    </Modal>
    <Pressable onPress={() => setOpen(true)} accessibilityLabel="avatar">
      <LinearGradient colors={['#4FA3FF', '#8B1CFF', '#E04BFF']} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={s.ring}>
        <View style={s.inner}>
          {url
            ? <Image source={{ uri: url }} style={s.image} onError={() => Alert.alert('خطأ', 'تعذر تحميل الصورة')} />
            : <MaterialCommunityIcons name="crown" size={44} color="#F5B942" />}
        </View>
      </LinearGradient>
    </Pressable>
    </>
  );
}

const s = StyleSheet.create({
  ring: { width: 96, height: 96, borderRadius: 48, padding: 3 },
  inner: { flex: 1, borderRadius: 45, backgroundColor: '#0D0A24', alignItems: 'center', justifyContent: 'center', overflow: 'hidden' },
  image: { width: 84, height: 84, borderRadius: 42 },
  viewer: { flex: 1, backgroundColor: 'rgba(5, 3, 26, 0.97)', alignItems: 'center', justifyContent: 'center', padding: 24 },
  close: { position: 'absolute', top: 48, left: 20 },
  big: { width: '100%', aspectRatio: 1, borderRadius: 20, borderWidth: 2, borderColor: '#8B1CFF' },
  actions: { alignSelf: 'stretch', gap: 12, marginTop: 28 },
  change: { flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'center', gap: 8, height: 50, borderRadius: 14, backgroundColor: '#8B1CFF' },
  delete: { flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'center', gap: 8, height: 50, borderRadius: 14, borderWidth: 1.5, borderColor: '#FF6B81' },
  actionText: { color: '#FFFFFF', fontSize: 15, fontWeight: '600' },
});
REVO_EOF
cat > 'app/src/app/profile.tsx' <<'REVO_EOF'
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { LinearGradient } from 'expo-linear-gradient';
import { ReactNode, useEffect, useState } from 'react';
import { Alert, Image, ImageSourcePropType, Pressable, ScrollView, Share, StyleProp, StyleSheet, Text, TextInput, View, ViewStyle } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Avatar from '../components/avatar';
import Header from '../components/header';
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
          <Pressable onPress={soon} style={s.plusBox} hitSlop={8}>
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
              {['منشورات', 'متابِعون', 'يتابع'].map((label) => (
                <View key={label} style={s.center}>
                  <Text style={s.count}>0</Text>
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

        <Pressable style={s.empty} onPress={soon}>
          <Pic uri={img.camera} size={52} color="#B26BFF" />
          <Text style={s.emptyTitle}>{emptyText[section]}</Text>
          {section === 0 && <Text style={s.muted}>انقر على + لنشر أول صورة أو فيديو</Text>}
        </Pressable>
      </ScrollView>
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
  emptyTitle: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
});
REVO_EOF
git add app/src
git rm -q revo-avatar.sh
git commit -qm "avatar viewer, smaller tabs"
echo "✅ تم التحديث"
