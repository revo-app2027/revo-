import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { useEffect, useState } from 'react';
import { Alert, Pressable, RefreshControl, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { clock, day, loadMessages, loadPeople, Message, openChat, useChats } from '../components/chats';
import Header from '../components/header';
import PersonAvatar from '../components/person-avatar';
import { usePosts } from '../components/posts';
import { go, useTab } from '../components/tabs-state';

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');
const filters = ['الكل', 'غير مقروءة', 'الدراسة', 'المجموعات'];

export default function Messages() {
  const { me, messages, people, loading } = useChats();
  const { following } = usePosts();
  const tab = useTab();
  const [query, setQuery] = useState('');
  const [filter, setFilter] = useState(0);

  useEffect(() => { if (tab === 'messages') loadMessages(true); }, [tab]);
  useEffect(() => { loadPeople(following); }, [following]);

  // محادثة لكل شخص: آخر رسالة وعدد غير المقروءة
  const chats = new Map<string, { last: Message; unread: number }>();
  for (const m of messages) {
    const other = m.sender_id === me ? m.receiver_id : m.sender_id;
    const chat = chats.get(other) ?? { last: m, unread: 0 };
    if (m.receiver_id === me && !m.read_at) chat.unread += 1;
    chats.set(other, chat);
  }

  const name = (id: string) => people[id]?.name || people[id]?.username || 'مستخدم REVO';
  const text = query.trim().toLowerCase();
  const shown = [...chats].filter(([id, chat]) =>
    (filter !== 1 || chat.unread > 0) &&
    (!text || name(id).toLowerCase().includes(text) || (people[id]?.username ?? '').includes(text)));
  const circles = [...new Set([...chats.keys(), ...following])].slice(0, 12);

  return (
    <SafeAreaView style={s.screen} edges={['top', 'left', 'right']}>
      <Header
        left={
          <Pressable onPress={() => go('search')} hitSlop={10} accessibilityLabel="new chat">
            <Ionicons name="create-outline" size={30} color="#FFFFFF" />
          </Pressable>
        }
        right={
          <Pressable onPress={soon} hitSlop={10}>
            <MaterialCommunityIcons name="format-list-bulleted" size={32} color="#FFFFFF" />
          </Pressable>
        }
      />
      <ScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={{ paddingBottom: 12 }}
        refreshControl={<RefreshControl refreshing={loading && tab === 'messages' && messages.length === 0} onRefresh={() => loadMessages(true)} tintColor="#8B1CFF" colors={['#8B1CFF']} progressBackgroundColor="#0D0A24" />}>
        <View style={s.box}>
          <Ionicons name="search" size={22} color="#A7A3C2" />
          <TextInput style={s.input} placeholder="بحث" placeholderTextColor="#A7A3C2" value={query} onChangeText={setQuery} />
        </View>

        <ScrollView horizontal showsHorizontalScrollIndicator={false} style={s.flip} contentContainerStyle={s.circles}>
          <Pressable style={[s.circle, s.flip]} onPress={soon}>
            <View style={s.add}><Ionicons name="add" size={30} color="#A7A3C2" /></View>
            <Text style={s.muted}>ملاحظتك</Text>
          </Pressable>
          {circles.map((id) => (
            <Pressable key={id} style={[s.circle, s.flip]} onPress={() => openChat(id)}>
              <PersonAvatar url={people[id]?.avatar_url} size={66} />
              <Text style={s.circleName} numberOfLines={1}>{name(id)}</Text>
            </Pressable>
          ))}
        </ScrollView>

        <View style={s.filters}>
          <Pressable style={s.tune} onPress={soon}><Ionicons name="options-outline" size={20} color="#FFFFFF" /></Pressable>
          {filters.map((label, i) => (
            <Pressable key={label} style={[s.chip, filter === i && s.chipOn]} onPress={() => (i < 2 ? setFilter(i) : soon())}>
              <Text style={[s.chipText, filter === i && { color: '#FFFFFF', fontWeight: '700' }]}>{label}</Text>
            </Pressable>
          ))}
        </View>

        {shown.map(([id, { last, unread }]) => {
          const official = people[id]?.username === 'revo' || people[id]?.username === 'revo_official';
          return (
            <Pressable key={id} style={s.row} onPress={() => openChat(id)}>
              <PersonAvatar url={people[id]?.avatar_url} size={60} />
              <View style={s.middle}>
                <View style={s.nameRow}>
                  <Text style={s.name} numberOfLines={1}>{name(id)}</Text>
                  {official && <MaterialCommunityIcons name="check-decagram" size={17} color="#8B4BFF" />}
                </View>
                <Text style={[s.preview, unread > 0 && { color: '#FFFFFF' }]} numberOfLines={2}>
                  {last.sender_id === me ? 'أنت: ' : ''}{last.body}
                </Text>
              </View>
              <View style={s.side}>
                <Text style={s.muted}>{day(last.created_at) === 'اليوم' ? clock(last.created_at) : day(last.created_at)}</Text>
                {unread > 0 && <View style={s.badge}><Text style={s.badgeText}>{unread}</Text></View>}
              </View>
            </Pressable>
          );
        })}
        {shown.length === 0 && <Text style={s.none}>{text || filter === 1 ? 'ما في نتائج' : 'ما في محادثات بعد. اكبس ✎ لتراسل حدا'}</Text>}
      </ScrollView>
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A' },
  box: { flexDirection: 'row-reverse', alignItems: 'center', gap: 10, margin: 14, paddingHorizontal: 16, height: 46, borderRadius: 12, backgroundColor: '#1A1730' },
  input: { flex: 1, color: '#FFFFFF', textAlign: 'right' },
  flip: { transform: [{ scaleX: -1 }] },
  circles: { paddingHorizontal: 12, gap: 14 },
  circle: { alignItems: 'center', gap: 4, width: 70 },
  add: { width: 66, height: 66, borderRadius: 33, backgroundColor: '#15112E', borderWidth: 1, borderColor: '#2A2550', alignItems: 'center', justifyContent: 'center' },
  circleName: { color: '#FFFFFF', fontSize: 12 },
  muted: { color: '#A7A3C2', fontSize: 12 },
  filters: { flexDirection: 'row-reverse', alignItems: 'center', gap: 7, paddingHorizontal: 10, paddingVertical: 14 },
  tune: { width: 38, height: 38, borderRadius: 19, borderWidth: 1, borderColor: '#2A2550', alignItems: 'center', justifyContent: 'center' },
  chip: { flexGrow: 1, height: 36, borderRadius: 18, borderWidth: 1, borderColor: '#2A2550', alignItems: 'center', justifyContent: 'center', paddingHorizontal: 8 },
  chipOn: { backgroundColor: '#8B1CFF', borderColor: '#B26BFF', boxShadow: '0 0 10px #8B1CFF' },
  chipText: { color: '#A7A3C2', fontSize: 12 },
  row: { flexDirection: 'row-reverse', alignItems: 'center', gap: 12, marginHorizontal: 14, paddingVertical: 12, borderBottomWidth: 1, borderColor: '#1C1838' },
  middle: { flex: 1, alignItems: 'flex-end', gap: 2 },
  nameRow: { flexDirection: 'row-reverse', alignItems: 'center', gap: 5 },
  name: { color: '#FFFFFF', fontSize: 16, fontWeight: '800', flexShrink: 1 },
  preview: { color: '#A7A3C2', fontSize: 13, textAlign: 'right' },
  side: { alignItems: 'flex-start', gap: 8, minWidth: 44 },
  badge: { minWidth: 22, height: 22, borderRadius: 11, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center', paddingHorizontal: 6 },
  badgeText: { color: '#FFFFFF', fontSize: 12, fontWeight: '700' },
  none: { color: '#A7A3C2', textAlign: 'center', marginTop: 30, paddingHorizontal: 20 },
});
