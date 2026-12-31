import Avatar from '../components/avatar';
import { router } from 'expo-router';
import { useEffect, useState } from 'react';
import { Alert, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { supabase } from '../lib/supabase';

export default function Profile() {
  const [p, setP] = useState({ username: '', name: '', bio: '' });
  const [editing, setEditing] = useState(false);

  useEffect(() => {
    (async () => {
      const { data: auth } = await supabase.auth.getUser();
      if (!auth.user) return;
      const { data } = await supabase.from('profiles').select().eq('id', auth.user.id).maybeSingle();
      if (data) setP({ username: data.username ?? '', name: data.name ?? '', bio: data.bio ?? '' });
    })();
  }, []);

  async function save() {
    const { data: auth } = await supabase.auth.getUser();
    if (!auth.user) return;
    const { error } = await supabase.from('profiles')
      .upsert({ id: auth.user.id, ...p, username: p.username.trim().toLowerCase() || null });
    if (error) Alert.alert('خطأ', error.message);
    else setEditing(false);
  }
  return (
    <SafeAreaView style={s.screen}>
      <ScrollView contentContainerStyle={s.body}>
        <View style={s.row}>
          <Pressable onPress={() => router.back()}><Text style={s.muted}>رجوع</Text></Pressable>
          <Text style={s.title}>{p.username || 'revo'}</Text>
        </View>
        <View style={s.row}>
          <Avatar />
          {['منشور', 'متابِع', 'متابَع'].map((l) => (
            <View key={l}><Text style={s.title}>0</Text><Text style={s.muted}>{l}</Text></View>
          ))}
        </View>
        <Text style={s.title}>{p.name}</Text>
        <Text style={s.muted}>{p.bio}</Text>
        {editing && (['username', 'name', 'bio'] as const).map((k) => (
          <TextInput key={k} style={s.input} autoCapitalize="none" value={p[k]}
            placeholder={k} placeholderTextColor="#A7A3C2" onChangeText={(v) => setP({ ...p, [k]: v })} />
        ))}
        <Pressable style={s.button} onPress={editing ? save : () => setEditing(true)}>
          <Text style={s.title}>{editing ? 'حفظ' : 'تعديل الملف'}</Text>
        </Pressable>
        <View style={s.grid}>
          {['#3B1A8F', '#1D3F99', '#5B1470', '#1A2A6C', '#6A22C9', '#152050'].map((c) => (
            <View key={c} style={[s.box, { backgroundColor: c }]} />
          ))}
        </View>
      </ScrollView>
    </SafeAreaView>
  );
}
const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A' },
  body: { padding: 16, gap: 16 },
  row: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' },
  title: { color: '#FFFFFF', fontSize: 18, fontWeight: '800', textAlign: 'center' },
  muted: { color: '#A7A3C2', textAlign: 'center' },
  crown: { fontSize: 48 },
  input: { backgroundColor: '#0D0A24', color: '#FFFFFF', borderRadius: 14, borderWidth: 1, borderColor: '#2F6BFF', padding: 12 },
  button: { backgroundColor: '#8B1CFF', borderRadius: 14, padding: 12 },
  grid: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'space-between', rowGap: 6 },
  box: { width: '32.5%', height: 115, borderRadius: 10 },
});
