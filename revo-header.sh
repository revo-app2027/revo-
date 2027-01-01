#!/bin/bash
set -e
cd "$(dirname "$0")"
cat > 'app/src/components/header.tsx' <<'REVO_EOF'
import { ReactNode } from 'react';
import { Image, StyleSheet, View } from 'react-native';
import { img } from './icons';

// نفس الشعار بنص كل الصفحات
export default function Header({ left, right }: { left?: ReactNode; right?: ReactNode }) {
  return (
    <View style={s.bar}>
      <View style={s.side}>{left}</View>
      <Image source={{ uri: img.logo }} style={s.logo} resizeMode="contain" />
      <View style={[s.side, s.end]}>{right}</View>
    </View>
  );
}

const s = StyleSheet.create({
  bar: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', height: 58, paddingHorizontal: 16, borderBottomWidth: 1, borderColor: '#1C1838' },
  side: { flexDirection: 'row', alignItems: 'center', gap: 16, width: 90 },
  end: { justifyContent: 'flex-end' },
  logo: { width: 128, height: 40 },
});
REVO_EOF
cat > 'app/src/components/soon.tsx' <<'REVO_EOF'
import { StyleSheet, Text, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Header from './header';

export default function Soon({ title }: { title: string }) {
  return (
    <SafeAreaView style={s.screen} edges={['top', 'left', 'right']}>
      <Header />
      <View style={s.body}>
        <Text style={s.title}>{title}</Text>
        <Text style={s.text}>قريباً</Text>
      </View>
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A' },
  body: { flex: 1, alignItems: 'center', justifyContent: 'center', gap: 8 },
  title: { color: '#FFFFFF', fontSize: 22, fontWeight: '800' },
  text: { color: '#A7A3C2', fontSize: 15 },
});
REVO_EOF
cat > 'app/src/components/tab-bar.tsx' <<'REVO_EOF'
import { LinearGradient } from 'expo-linear-gradient';
import { useEffect, useState } from 'react';
import { Animated, Image, Pressable, StyleSheet, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { img } from './icons';
import { go, useTab } from './tabs-state';

// من اليسار إلى اليمين
const items = [
  ['profile', img.person], ['search', img.search], ['messages', img.chat], ['reels', img.bReels], ['index', img.home],
] as const;

export default function TabBar() {
  const tab = useTab();
  const insets = useSafeAreaInsets();
  const [width, setWidth] = useState(0);
  const active = items.findIndex(([name]) => name === tab);
  const [x] = useState(() => new Animated.Value(active));
  const slot = width / items.length;

  useEffect(() => {
    Animated.spring(x, { toValue: active, useNativeDriver: true, speed: 14, bounciness: 6 }).start();
  }, [active, x]);

  return (
    <View style={[s.wrap, { paddingBottom: insets.bottom + 8 }]}>
      <LinearGradient colors={['#4FA3FF', '#8B1CFF', '#E04BFF']} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={s.border}>
        <View style={s.bar} onLayout={(e) => setWidth(e.nativeEvent.layout.width)}>
          {width > 0 && (
            <Animated.View pointerEvents="none"
              style={[s.spot, { width: slot, transform: [{ translateX: Animated.multiply(x, slot) }] }]}>
              <Image source={{ uri: img.spot }} style={{ width: slot, height: 60 }} resizeMode="stretch" />
              <View style={s.lamp} />
            </Animated.View>
          )}
          {items.map(([name, uri], i) => (
            <Pressable key={name} style={s.item} accessibilityLabel={name} onPress={() => go(name)}>
              <Image source={{ uri }} style={[s.icon, { tintColor: i === active ? '#FFFFFF' : '#A7A3C2' }]} />
            </Pressable>
          ))}
        </View>
      </LinearGradient>
    </View>
  );
}

const s = StyleSheet.create({
  wrap: { backgroundColor: '#05031A', paddingHorizontal: 14, paddingTop: 12 },
  border: { borderRadius: 32, padding: 1.5, boxShadow: '0 0 14px 2px rgba(139, 28, 255, 0.55)' },
  bar: { flexDirection: 'row', direction: 'ltr', height: 62, borderRadius: 31, backgroundColor: '#0D0A24', overflow: 'hidden' },
  item: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  icon: { width: 25, height: 25 },
  spot: { position: 'absolute', top: 0, left: 0, alignItems: 'center' },
  lamp: { position: 'absolute', top: 0, width: 34, height: 4, borderBottomLeftRadius: 4, borderBottomRightRadius: 4, backgroundColor: '#E04BFF', boxShadow: '0 0 10px #E04BFF' },
});
REVO_EOF
cat > 'app/src/app/index.tsx' <<'REVO_EOF'
import Header from '../components/header';
import { Ionicons } from '@expo/vector-icons';
import { Alert, Pressable, Image, ScrollView, StyleSheet, Text, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';

const C = { bg: '#05031A', card: '#0D0A24', purple: '#8B1CFF', blue: '#2F6BFF', text: '#FFFFFF', muted: '#A7A3C2' };

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');

const stories = [
  ['قصتك', '➕'], ['مميز', '👑'], ['أصدقاء', '🌴'], ['متابعة', '💜'], ['REVO', '🦁'],
  ];

      export default function Home() {
        return (
            <SafeAreaView style={s.screen} edges={['top', 'left', 'right']}>
                  <Header
        left={
          <Pressable onPress={soon} hitSlop={10} accessibilityLabel="notifications">
            <Ionicons name="heart-outline" size={30} color={C.text} />
          </Pressable>
        }
        right={
          <Pressable onPress={soon} hitSlop={10} style={s.plus} accessibilityLabel="add">
            <Ionicons name="add" size={22} color={C.text} />
          </Pressable>
        }
      />

      <ScrollView>
                                                                                            <View style={s.stories}>
                                                                                                      {stories.map(([name, icon]) => (
                                                                                                                  <View key={name} style={s.center}>
                                                                                                                                <View style={s.ring}><Text style={s.emoji}>{icon}</Text></View>
                                                                                                                                              <Text style={s.small}>{name}</Text>
                                                                                                                                                          </View>
                                                                                                                                                                    ))}
                                                                                                                                                                            </View>

                                                                                                                                                                                    <View style={s.card}>
                                                                                                                                                                                              <View style={s.row}>
                                                                                                                                                                                                          <Text style={s.bold}>revo_official</Text>
                                                                                                                                                                                                                      <Ionicons name="ellipsis-vertical" size={20} color={C.text} />
                                                                                                                                                                                                                                </View>
                                                                                                                                                                                                                                          <Image source={{ uri: 'https://picsum.photos/seed/revo/800/600' }} style={s.photo} />
                                                                                                                                                                                                                                                    <View style={s.row}>
                                                                                                                                                                                                                                                                <View style={s.icons}>
                                                                                                                                                                                                                                                                              <Ionicons name="heart" size={26} color={C.purple} />
                                                                                                                                                                                                                                                                                            <Ionicons name="chatbubble-outline" size={24} color={C.text} />
                                                                                                                                                                                                                                                                                                          <Ionicons name="repeat" size={26} color={C.text} />
                                                                                                                                                                                                                                                                                                                      </View>
                                                                                                                                                                                                                                                                                                                                  <Ionicons name="bookmark-outline" size={24} color={C.text} />
                                                                                                                                                                                                                                                                                                                                            </View>
                                                                                                                                                                                                                                                                                                                                                      <Text style={s.caption}>بعض التفاصيل... تصنع سعادة كبيرة 💜</Text>
                                                                                                                                                                                                                                                                                                                                                              </View>
                                                                                                                                                                                                                                                                                                                                                                    </ScrollView>
                                                                                                                                                                                                                                                                                                                                                                                                                                                </SafeAreaView>
                                                                                                                                                                                                                                                                                                                                                                                                                                                  );
                                                                                                                                                                                                                                                                                                                                                                                                                                                  }

                                                                                                                                                                                                                                                                                                                                                                                                                                                  const s = StyleSheet.create({
                                                                                                                                                                                                                                                                                                                                                                                                                                                    screen: { flex: 1, backgroundColor: C.bg },
                                                                                                                                                                                                                                                                                                                                                                                                                                                      row: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', padding: 12 },
                                                                                                                                                                                                                                                                                                                                                                                                                                                        icons: { flexDirection: 'row', gap: 18 },
  plus: { borderWidth: 2, borderColor: '#FFFFFF', borderRadius: 8, padding: 2 },
                                                                                                                                                                                                                                                                                                                                                                                                                                                            stories: { flexDirection: 'row', justifyContent: 'space-around', paddingVertical: 10 },
                                                                                                                                                                                                                                                                                                                                                                                                                                                              center: { alignItems: 'center', gap: 4 },
                                                                                                                                                                                                                                                                                                                                                                                                                                                                ring: { width: 62, height: 62, borderRadius: 31, borderWidth: 2, borderColor: C.purple, backgroundColor: C.card, alignItems: 'center', justifyContent: 'center' },
                                                                                                                                                                                                                                                                                                                                                                                                                                                                  emoji: { fontSize: 26 },
                                                                                                                                                                                                                                                                                                                                                                                                                                                                    small: { color: C.text, fontSize: 12 },
                                                                                                                                                                                                                                                                                                                                                                                                                                                                      card: { backgroundColor: C.card, margin: 8, borderRadius: 18, borderWidth: 1, borderColor: '#2A1F66', overflow: 'hidden' },
                                                                                                                                                                                                                                                                                                                                                                                                                                                                        bold: { color: C.text, fontWeight: '700' },
                                                                                                                                                                                                                                                                                                                                                                                                                                                                          photo: { width: '100%', height: 300 },
                                                                                                                                                                                                                                                                                                                                                                                                                                                                            caption: { color: C.muted, paddingHorizontal: 12, paddingBottom: 14, textAlign: 'right' },
                                                                                                                                                                                                                                                                                                                                                                                                                                                                              })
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
      <Pic uri={uri} size={64} />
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
              <Ionicons name="add" size={28} color="#FFFFFF" />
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
              <Pic uri={uri} size={30} color={i === section ? '#B26BFF' : '#A7A3C2'} />
              <Text style={[s.muted, i === section && { color: '#FFFFFF' }]}>{label}</Text>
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
  newStory: { width: 64, height: 64, borderRadius: 32, borderWidth: 2, borderColor: '#35305C', backgroundColor: '#0D0A24', alignItems: 'center', justifyContent: 'center' },
  storyText: { color: '#FFFFFF', fontSize: 11 },
  sections: { flexDirection: 'row-reverse' },
  section: { flex: 1, alignItems: 'center', paddingTop: 10 },
  line: { position: 'absolute', left: 0, right: 0, bottom: 1, height: 1, backgroundColor: '#3A3564' },
  underline: { height: 3, alignSelf: 'stretch', marginTop: 4, borderRadius: 2 },
  underlineOn: { backgroundColor: '#B26BFF', boxShadow: '0 0 8px #B26BFF' },
  empty: { margin: 16, minHeight: 190, alignItems: 'center', justifyContent: 'center', gap: 6, borderRadius: 16, borderWidth: 1, borderStyle: 'dashed', borderColor: '#35305C', backgroundColor: '#0D0A24' },
  emptyTitle: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
});
REVO_EOF
git add app/src
git rm -q revo-header.sh
git commit -qm "same header everywhere"
echo "✅ تم التحديث"
