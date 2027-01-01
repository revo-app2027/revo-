import { Cairo_400Regular, Cairo_600SemiBold, Cairo_800ExtraBold, useFonts } from '@expo-google-fonts/cairo';
import { Rye_400Regular } from '@expo-google-fonts/rye';
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { LinearGradient } from 'expo-linear-gradient';
import { router } from 'expo-router';
import { ReactNode, useEffect, useState } from 'react';
import { Alert, Pressable, ScrollView, Share, StyleProp, StyleSheet, Text, TextInput, View, ViewStyle } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Avatar from '../components/avatar';
import { supabase } from '../lib/supabase';

type Icon = keyof typeof Ionicons.glyphMap;
type MIcon = keyof typeof MaterialCommunityIcons.glyphMap;

const glow = ['#4FA3FF', '#8B1CFF', '#E04BFF'] as const;
const fields = [['username', 'اسم المستخدم'], ['name', 'الاسم'], ['bio', 'نبذة عنك']] as const;
const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');
const goHome = () => (router.canGoBack() ? router.back() : router.replace('/'));

function Ring({ children, style, inner }: { children: ReactNode; style: StyleProp<ViewStyle>; inner: StyleProp<ViewStyle> }) {
  return (
    <LinearGradient colors={glow} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={style}>
      <View style={inner}>{children}</View>
    </LinearGradient>
  );
}

export default function Profile() {
  const [fontsReady] = useFonts({ Cairo_400Regular, Cairo_600SemiBold, Cairo_800ExtraBold, Rye_400Regular });
  const [p, setP] = useState({ username: '', name: '', bio: '' });
  const [editing, setEditing] = useState(false);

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

  if (!fontsReady) return <View style={s.screen} />;

  const official = p.username === 'revo' || p.username === 'revo_official';
  const iconButton = (name: Icon, onPress: () => void) => (
    <Pressable onPress={onPress} hitSlop={8}>
      <Ionicons name={name} size={26} color="#FFFFFF" />
    </Pressable>
  );
  const highlight = (label: string, child: ReactNode) => (
    <Pressable key={label} style={s.center} onPress={soon}>
      <Ring style={s.story} inner={s.storyInner}>{child}</Ring>
      <Text style={s.storyText}>{label}</Text>
    </Pressable>
  );

  return (
    <SafeAreaView style={s.screen}>
      <View style={s.topBar}>
        <View style={s.side}>
          <Pressable onPress={soon} style={s.plusBox} hitSlop={8}>
            <Ionicons name="add" size={20} color="#FFFFFF" />
          </Pressable>
          {iconButton('ellipsis-horizontal', soon)}
        </View>
        <View style={s.center}>
          <MaterialCommunityIcons name="crown" size={28} color="#F5B942" style={{ marginBottom: -8 }} />
          <Text style={s.logo}>REVO</Text>
        </View>
        <View style={[s.side, { justifyContent: 'flex-end' }]}>
          {iconButton('settings-outline', settings)}
          {iconButton('chevron-forward', goHome)}
        </View>
      </View>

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

        <Text style={s.bio}>{p.bio || (official ? 'التطبيق الرسمي لـ REVO • تواصل، شارك، استكشف ✨' : 'تواصل، شارك، استكشف ✨')}</Text>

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
          <Pressable style={s.addButton} onPress={soon}>
            <Ionicons name="add" size={24} color="#FFFFFF" />
          </Pressable>
        </View>

        {editing && fields.map(([key, label]) => (
          <TextInput key={key} style={s.input} placeholder={label} placeholderTextColor="#A7A3C2"
            autoCapitalize="none" value={p[key]} onChangeText={(v) => setP({ ...p, [key]: v })} />
        ))}

        <View style={s.stories}>
          <Pressable style={s.center} onPress={soon}>
            <View style={[s.story, s.newStory]}>
              <Ionicons name="add" size={28} color="#FFFFFF" />
            </View>
            <Text style={s.storyText}>أضف جديد</Text>
          </Pressable>
          {highlight('مميز', <MaterialCommunityIcons name="crown-outline" size={30} color="#B26BFF" />)}
          {highlight('أصدقاء', <Ionicons name="moon" size={26} color="#8FA8FF" />)}
          {highlight('متابعة', <Ionicons name="heart-outline" size={30} color="#E04BFF" />)}
          {highlight('REVO', <Text style={s.storyLogo}>R</Text>)}
        </View>

        <View style={s.sections}>
          {([['نشر', 'grid'], ['ريلز', 'play-box-outline'], ['إعادة نشر', 'repeat'], ['المحفوظات', 'bookmark-outline']] as [string, MIcon][])
            .map(([label, icon], i) => (
              <Pressable key={label} style={[s.section, i === 0 && s.sectionActive]} onPress={i === 0 ? undefined : soon}>
                <MaterialCommunityIcons name={icon} size={28} color={i === 0 ? '#B26BFF' : '#A7A3C2'} />
                <Text style={[s.muted, i === 0 && { color: '#FFFFFF' }]}>{label}</Text>
              </Pressable>
            ))}
        </View>

        <Pressable style={s.empty} onPress={soon}>
          <MaterialCommunityIcons name="camera-plus-outline" size={46} color="#B26BFF" />
          <Text style={s.emptyTitle}>لا توجد منشورات بعد</Text>
          <Text style={s.muted}>انقر على + لنشر أول صورة أو فيديو</Text>
        </Pressable>
      </ScrollView>

      <Ring style={s.tabRing} inner={s.tabBar}>
        {([['ملفك الشخصي', 'account'], ['بحث', 'magnify'], ['الرسائل', 'message-processing-outline'], ['ريلز', 'play-box-outline'], ['الرئيسية', 'home-outline']] as [string, MIcon][])
          .map(([label, icon], i) => (
            <Pressable key={label} style={s.center} hitSlop={10} onPress={i === 0 ? undefined : i === 4 ? goHome : soon}>
              <MaterialCommunityIcons name={icon} size={26} color={i === 0 ? '#B26BFF' : '#FFFFFF'} />
              <Text style={[s.tabText, i === 0 && s.active]}>{label}</Text>
            </Pressable>
          ))}
      </Ring>
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A' },
  center: { alignItems: 'center' },
  topBar: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 16, paddingBottom: 6, borderBottomWidth: 1, borderColor: '#1C1838' },
  side: { flexDirection: 'row', alignItems: 'center', gap: 16, width: 90 },
  plusBox: { borderWidth: 2, borderColor: '#FFFFFF', borderRadius: 8, padding: 2 },
  logo: { color: '#C79BFF', fontSize: 30, fontFamily: 'Rye_400Regular', textShadowColor: '#8B1CFF', textShadowRadius: 14 },
  header: { flexDirection: 'row-reverse', alignItems: 'center', gap: 14, paddingHorizontal: 16, paddingTop: 14 },
  info: { flex: 1, alignItems: 'flex-end' },
  nameRow: { flexDirection: 'row-reverse', alignItems: 'center', gap: 6 },
  name: { color: '#FFFFFF', fontSize: 19, fontFamily: 'Cairo_800ExtraBold' },
  handle: { color: '#A7A3C2', fontSize: 13, fontFamily: 'Cairo_400Regular' },
  counts: { flexDirection: 'row-reverse', gap: 22 },
  count: { color: '#FFFFFF', fontSize: 17, fontFamily: 'Cairo_800ExtraBold' },
  muted: { color: '#A7A3C2', fontSize: 12, fontFamily: 'Cairo_400Regular' },
  bio: { color: '#FFFFFF', fontSize: 12, textAlign: 'right', paddingHorizontal: 16, paddingVertical: 10, fontFamily: 'Cairo_400Regular' },
  buttons: { flexDirection: 'row-reverse', gap: 8, paddingHorizontal: 16 },
  border: { borderRadius: 12, padding: 1.5 },
  button: { height: 40, borderRadius: 11, backgroundColor: '#0D0A24', alignItems: 'center', justifyContent: 'center' },
  buttonText: { color: '#FFFFFF', fontSize: 12, fontFamily: 'Cairo_600SemiBold' },
  addButton: { width: 43, height: 43, borderRadius: 12, borderWidth: 1.5, borderColor: '#35305C', backgroundColor: '#0D0A24', alignItems: 'center', justifyContent: 'center' },
  input: { marginHorizontal: 16, marginTop: 10, backgroundColor: '#0D0A24', color: '#FFFFFF', borderRadius: 14, borderWidth: 1, borderColor: '#2F6BFF', paddingHorizontal: 14, paddingVertical: 10, textAlign: 'right', fontFamily: 'Cairo_400Regular' },
  stories: { flexDirection: 'row-reverse', justifyContent: 'space-around', paddingVertical: 12, paddingHorizontal: 8, borderBottomWidth: 1, borderColor: '#1C1838' },
  story: { width: 62, height: 62, borderRadius: 31, padding: 2 },
  storyInner: { flex: 1, borderRadius: 29, backgroundColor: '#0D0A24', alignItems: 'center', justifyContent: 'center' },
  newStory: { borderWidth: 2, borderColor: '#35305C', backgroundColor: '#0D0A24', alignItems: 'center', justifyContent: 'center' },
  storyLogo: { color: '#C79BFF', fontSize: 28, fontFamily: 'Rye_400Regular' },
  storyText: { color: '#FFFFFF', fontSize: 11, fontFamily: 'Cairo_400Regular' },
  sections: { flexDirection: 'row-reverse' },
  section: { flex: 1, alignItems: 'center', paddingTop: 10, paddingBottom: 4, borderBottomWidth: 2, borderColor: '#1C1838' },
  sectionActive: { borderColor: '#B26BFF' },
  empty: { margin: 16, minHeight: 190, alignItems: 'center', justifyContent: 'center', gap: 6, borderRadius: 16, borderWidth: 1, borderStyle: 'dashed', borderColor: '#35305C', backgroundColor: '#0D0A24' },
  emptyTitle: { color: '#FFFFFF', fontSize: 16, fontFamily: 'Cairo_800ExtraBold' },
  tabRing: { marginHorizontal: 10, marginBottom: 8, borderRadius: 30, padding: 1.5 },
  tabBar: { flexDirection: 'row', justifyContent: 'space-around', paddingVertical: 8, borderRadius: 29, backgroundColor: '#0D0A24' },
  tabText: { color: '#FFFFFF', fontSize: 11, fontFamily: 'Cairo_400Regular' },
  active: { color: '#B26BFF', fontFamily: 'Cairo_800ExtraBold' },
});
