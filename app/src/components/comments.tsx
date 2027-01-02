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
