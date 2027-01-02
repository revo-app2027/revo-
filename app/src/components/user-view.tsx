import { Ionicons } from '@expo/vector-icons';
import { useEffect, useState } from 'react';
import { ActivityIndicator, Alert, Image, Modal, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { supabase } from '../lib/supabase';
import { openChat } from './chats';
import { ratio } from './ratio';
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

  if (!info) return <View style={s.screen}><ActivityIndicator color="#1C73FF" style={{ marginTop: 120 }} /></View>;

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
            : <View style={s.avatar}><Ionicons name="person" size={40} color="#A3ADC2" /></View>}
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
          <Image source={{ uri: photo.image_url }} style={[s.big, { aspectRatio: ratio(photo.image_url) }]} />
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
  screen: { flex: 1, backgroundColor: '#050B18' },
  top: { flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 12, height: 56 },
  title: { color: '#FFFFFF', fontSize: 17, fontWeight: '800' },
  header: { flexDirection: 'row-reverse', alignItems: 'center', gap: 16, paddingHorizontal: 16, paddingVertical: 10 },
  avatar: { width: 86, height: 86, borderRadius: 43, borderWidth: 2, borderColor: '#1C73FF', alignItems: 'center', justifyContent: 'center' },
  counts: { flex: 1, flexDirection: 'row-reverse', justifyContent: 'space-around' },
  count: { color: '#FFFFFF', fontSize: 17, fontWeight: '800' },
  muted: { color: '#A3ADC2', fontSize: 12 },
  name: { color: '#FFFFFF', fontWeight: '700', textAlign: 'right', paddingHorizontal: 16 },
  bio: { color: '#FFFFFF', fontSize: 13, textAlign: 'right', paddingHorizontal: 16 },
  buttons: { flexDirection: 'row-reverse', gap: 10, margin: 16 },
  follow: { flex: 1, height: 44, borderRadius: 12, backgroundColor: '#1C73FF', alignItems: 'center', justifyContent: 'center' },
  followed: { backgroundColor: '#0D1421', borderWidth: 1, borderColor: '#303F5C' },
  followText: { color: '#FFFFFF', fontWeight: '700' },
  grid: { flexDirection: 'row-reverse', flexWrap: 'wrap' },
  cell: { width: '33.33%', aspectRatio: 1, padding: 1 },
  thumb: { width: '100%', height: '100%' },
  viewer: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, backgroundColor: 'rgba(5, 11, 24, 0.97)', justifyContent: 'center', gap: 14 },
  big: { width: '100%', maxHeight: '75%' },
});
