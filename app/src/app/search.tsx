import { Ionicons } from '@expo/vector-icons';
import { useEffect, useState } from 'react';
import { Alert, Image, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Header from '../components/header';
import { openUser, toggleFollow, usePosts } from '../components/posts';
import { useTab } from '../components/tabs-state';
import { supabase } from '../lib/supabase';

type User = { id: string; username: string; name: string | null; avatar_url: string | null };

export default function Search() {
  const [query, setQuery] = useState('');
  const [users, setUsers] = useState<User[]>([]);
  const { me, following } = usePosts();
  const tab = useTab();

  useEffect(() => {
    if (tab !== 'search' || !me) return;
    let current = true;
    const timer = setTimeout(async () => {
      const text = query.replace(/[^\p{L}\p{N}_. ]/gu, '').trim();
      let request = supabase.from('profiles').select('id, username, name, avatar_url').not('username', 'is', null).neq('id', me);
      if (text) request = request.or(`username.ilike.%${text}%,name.ilike.%${text}%`);
      const { data, error } = await request.order('username').limit(30);
      if (!current) return;
      if (error) Alert.alert('خطأ', error.message);
      else setUsers(data as User[]);
    }, 300);
    return () => { current = false; clearTimeout(timer); };
  }, [query, tab, me]);

  return (
    <SafeAreaView style={s.screen} edges={['top', 'left', 'right']}>
      <Header />
      <View style={s.box}>
        <Ionicons name="search" size={20} color="#A7A3C2" />
        <TextInput style={s.input} placeholder="ابحث عن شخص..." placeholderTextColor="#A7A3C2" autoCapitalize="none" value={query} onChangeText={setQuery} />
      </View>
      <ScrollView keyboardShouldPersistTaps="handled">
        {users.length === 0 && <Text style={s.none}>ما في نتائج</Text>}
        {users.map((user) => {
          const on = following.includes(user.id);
          return (
            <Pressable key={user.id} style={s.row} onPress={() => openUser(user.id)}>
              {user.avatar_url
                ? <Image source={{ uri: user.avatar_url }} style={s.avatar} />
                : <View style={s.avatar}><Ionicons name="person" size={22} color="#A7A3C2" /></View>}
              <View style={s.names}>
                <Text style={s.username}>{user.username}</Text>
                {user.name ? <Text style={s.name}>{user.name}</Text> : null}
              </View>
              <Pressable style={[s.follow, on && s.followed]} onPress={() => toggleFollow(user.id)}>
                <Text style={s.followText}>{on ? 'إلغاء المتابعة' : 'متابعة'}</Text>
              </Pressable>
            </Pressable>
          );
        })}
      </ScrollView>
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A' },
  box: { flexDirection: 'row-reverse', alignItems: 'center', gap: 8, margin: 12, paddingHorizontal: 14, height: 46, borderRadius: 23, borderWidth: 1, borderColor: '#2F6BFF', backgroundColor: '#0D0A24' },
  input: { flex: 1, color: '#FFFFFF', textAlign: 'right' },
  none: { color: '#A7A3C2', textAlign: 'center', marginTop: 30 },
  row: { flexDirection: 'row-reverse', alignItems: 'center', gap: 12, paddingHorizontal: 14, paddingVertical: 9 },
  avatar: { width: 48, height: 48, borderRadius: 24, borderWidth: 1.5, borderColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
  names: { flex: 1, alignItems: 'flex-end' },
  username: { color: '#FFFFFF', fontSize: 15, fontWeight: '700' },
  name: { color: '#A7A3C2', fontSize: 12 },
  follow: { minWidth: 92, height: 34, paddingHorizontal: 12, borderRadius: 10, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
  followed: { backgroundColor: '#0D0A24', borderWidth: 1, borderColor: '#35305C' },
  followText: { color: '#FFFFFF', fontSize: 12, fontWeight: '600' },
});
