import { Cairo_400Regular, Cairo_600SemiBold, Cairo_800ExtraBold, useFonts } from '@expo-google-fonts/cairo';
import { Ionicons } from '@expo/vector-icons';
import { router } from 'expo-router';
import { useEffect, useState } from 'react';
import { Alert, Pressable, ScrollView, Share, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Avatar from '../components/avatar';
import { supabase } from '../lib/supabase';

const boxes = ['#3B1A8F', '#1D3F99', '#5B1470', '#1A2A6C', '#6A22C9', '#152050'];
const fields = [['username', 'اسم المستخدم'], ['name', 'الاسم'], ['bio', 'نبذة عنك']] as const;
const tabs = [
  ['home', 'الرئيسية'], ['search', 'بحث'], ['film-outline', 'ريلز'],
  ['chatbubble-ellipses-outline', 'الرسائل'], ['person', 'ملفي'],
] as const;

export default function Profile() {
  const [fontsReady] = useFonts({ Cairo_400Regular, Cairo_600SemiBold, Cairo_800ExtraBold });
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

  if (!fontsReady) return <View style={s.screen} />;

  return (
    <SafeAreaView style={s.screen}>
      <ScrollView contentContainerStyle={s.body}>
        <View style={s.between}>
          <Text style={s.logo}>REVO</Text>
          <Text style={s.title}>{p.username || 'revo'}</Text>
        </View>

        <View style={s.header}>
          <Avatar />
          {['منشور', 'متابِع', 'متابَع'].map((label) => (
            <View key={label} style={s.center}>
              <Text style={s.title}>0</Text>
              <Text style={s.muted}>{label}</Text>
            </View>
          ))}
        </View>

        <View>
          <Text style={s.name}>{p.name}</Text>
          <Text style={s.bio}>{p.bio}</Text>
        </View>

        {editing && fields.map(([key, label]) => (
          <TextInput key={key} style={s.input} placeholder={label} placeholderTextColor="#A7A3C2"
            autoCapitalize="none" value={p[key]} onChangeText={(v) => setP({ ...p, [key]: v })} />
        ))}

        <View style={s.buttons}>
          <Pressable style={[s.button, s.primary]} onPress={editing ? save : () => setEditing(true)}>
            <Text style={s.buttonText}>{editing ? 'حفظ' : 'تعديل الملف'}</Text>
          </Pressable>
          <Pressable style={[s.button, s.secondary]} onPress={() => Share.share({ message: 'تابعني على REVO: ' + p.username })}>
            <Text style={s.buttonText}>مشاركة</Text>
          </Pressable>
        </View>

        <View style={s.grid}>
          {boxes.map((color) => <View key={color} style={[s.box, { backgroundColor: color }]} />)}
        </View>
      </ScrollView>

      <View style={s.tabBar}>
        {tabs.map(([icon, label], i) => (
          <Pressable key={label} style={s.center} hitSlop={10} onPress={() => { if (i === 0) router.back(); }}>
            <Ionicons name={icon} size={24} color={i === 4 ? '#8B1CFF' : '#FFFFFF'} />
            <Text style={[s.tabText, i === 4 && s.active]}>{label}</Text>
          </Pressable>
        ))}
      </View>
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A' },
  body: { padding: 16, gap: 16 },
  between: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' },
  header: { flexDirection: 'row-reverse', justifyContent: 'space-between', alignItems: 'center' },
  center: { alignItems: 'center' },
  logo: { color: '#8B1CFF', fontSize: 22, fontFamily: 'Cairo_800ExtraBold' },
  title: { color: '#FFFFFF', fontSize: 19, fontFamily: 'Cairo_800ExtraBold' },
  muted: { color: '#A7A3C2', fontSize: 13, fontFamily: 'Cairo_400Regular' },
  name: { color: '#FFFFFF', fontSize: 15, textAlign: 'right', fontFamily: 'Cairo_800ExtraBold' },
  bio: { color: '#FFFFFF', fontSize: 14, textAlign: 'right', fontFamily: 'Cairo_400Regular' },
  input: { backgroundColor: '#0D0A24', color: '#FFFFFF', borderRadius: 14, borderWidth: 1, borderColor: '#2F6BFF', paddingHorizontal: 14, paddingVertical: 10, textAlign: 'right', fontFamily: 'Cairo_400Regular' },
  buttons: { flexDirection: 'row-reverse', gap: 10 },
  button: { flex: 1, height: 44, borderRadius: 14, alignItems: 'center', justifyContent: 'center' },
  primary: { backgroundColor: '#8B1CFF' },
  secondary: { backgroundColor: '#0D0A24', borderWidth: 1.5, borderColor: '#2F6BFF' },
  buttonText: { color: '#FFFFFF', fontSize: 14, fontFamily: 'Cairo_600SemiBold' },
  grid: { flexDirection: 'row-reverse', flexWrap: 'wrap', justifyContent: 'space-between', rowGap: 4 },
  box: { width: '32.5%', height: 115, borderRadius: 10 },
  tabBar: { flexDirection: 'row', justifyContent: 'space-around', backgroundColor: '#0D0A24', margin: 10, paddingVertical: 8, borderRadius: 30, borderWidth: 1.5, borderColor: '#2F6BFF' },
  tabText: { color: '#FFFFFF', fontSize: 11, fontFamily: 'Cairo_400Regular' },
  active: { color: '#B26BFF', fontFamily: 'Cairo_800ExtraBold' },
});
