import { Ionicons } from '@expo/vector-icons';
import { useEffect, useState } from 'react';
import { ActivityIndicator, Alert, FlatList, KeyboardAvoidingView, Modal, Pressable, StyleSheet, Text, TextInput, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { clock, closeChat, day, deleteMessage, markRead, Message, sendMessage, useChats } from './chats';
import PersonAvatar from './person-avatar';

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');

function Page({ id }: { id: string }) {
  const { me, messages, people } = useChats();
  const insets = useSafeAreaInsets();
  const [text, setText] = useState('');
  const [sending, setSending] = useState(false);
  const person = people[id];
  const list = messages.filter((m) => m.sender_id === id || m.receiver_id === id);

  useEffect(() => { markRead(id); }, [id, messages]);

  async function send() {
    const body = text.trim();
    if (!body || sending) return;
    setSending(true);
    try {
      await sendMessage(id, body);
      setText('');
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    }
    setSending(false);
  }

  const remove = (message: Message) => Alert.alert('حذف الرسالة', 'بتنحذف من عند الطرفين', [
    { text: 'إلغاء', style: 'cancel' },
    { text: 'حذف', style: 'destructive', onPress: () => { deleteMessage(message.id); } },
  ]);

  return (
    <KeyboardAvoidingView behavior="padding" style={[s.screen, { paddingTop: insets.top, paddingBottom: insets.bottom }]}>
      <View style={s.top}>
        <Pressable onPress={closeChat} hitSlop={12} accessibilityLabel="back">
          <Ionicons name="arrow-forward" size={28} color="#FFFFFF" />
        </Pressable>
        <PersonAvatar url={person?.avatar_url} size={46} />
        <View style={s.names}>
          <Text style={s.title} numberOfLines={1}>{person?.name || person?.username || 'مستخدم REVO'}</Text>
          {person?.username ? <Text style={s.sub}>@{person.username}</Text> : null}
        </View>
        <Pressable onPress={soon} hitSlop={8}><Ionicons name="call-outline" size={24} color="#FFFFFF" /></Pressable>
        <Pressable onPress={soon} hitSlop={8}><Ionicons name="videocam-outline" size={26} color="#FFFFFF" /></Pressable>
        <Pressable onPress={soon} hitSlop={8}><Ionicons name="ellipsis-vertical" size={22} color="#FFFFFF" /></Pressable>
      </View>

      <FlatList
        inverted={list.length > 0}
        data={list}
        keyExtractor={(m) => m.id}
        contentContainerStyle={s.list}
        keyboardShouldPersistTaps="handled"
        ListEmptyComponent={<Text style={s.none}>ابعت أول رسالة 👋</Text>}
        renderItem={({ item, index }) => {
          const mine = item.sender_id === me;
          const older = list[index + 1];
          const newDay = !older || day(older.created_at) !== day(item.created_at);
          return (
            <View>
              {newDay && <Text style={s.day}>{day(item.created_at)}</Text>}
              <Pressable onLongPress={mine ? () => remove(item) : undefined} style={[s.bubble, mine ? s.mine : s.theirs]}>
                <Text style={s.body}>{item.body}</Text>
                <View style={s.meta}>
                  {mine && <Ionicons name={item.read_at ? 'checkmark-done' : 'checkmark'} size={15} color={item.read_at ? '#B26BFF' : '#A7A3C2'} />}
                  <Text style={s.time}>{clock(item.created_at)}</Text>
                </View>
              </Pressable>
            </View>
          );
        }}
      />

      <View style={s.bar}>
        <View style={s.pill}>
          <Pressable onPress={soon} hitSlop={6}><Ionicons name="mic-outline" size={24} color="#A7A3C2" /></Pressable>
          <Pressable onPress={soon} hitSlop={6}><Ionicons name="attach" size={26} color="#A7A3C2" /></Pressable>
          <TextInput style={s.input} placeholder="اكتب رسالة..." placeholderTextColor="#A7A3C2" value={text} onChangeText={setText} maxLength={2000} multiline />
          <Pressable onPress={soon} hitSlop={6}><Ionicons name="happy-outline" size={24} color="#A7A3C2" /></Pressable>
          <Pressable style={s.send} onPress={send} disabled={sending} accessibilityLabel="send">
            {sending ? <ActivityIndicator color="#FFFFFF" /> : <Ionicons name="paper-plane-outline" size={22} color="#FFFFFF" />}
          </Pressable>
        </View>
      </View>
    </KeyboardAvoidingView>
  );
}

export default function Chat() {
  const { open } = useChats();
  return (
    <Modal visible={!!open} animationType="slide" onRequestClose={closeChat}>
      {open ? <Page key={open} id={open} /> : null}
    </Modal>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#0A0718' },
  top: { flexDirection: 'row-reverse', alignItems: 'center', gap: 12, paddingHorizontal: 12, paddingVertical: 10, borderBottomWidth: 1, borderColor: '#2A1F66' },
  names: { flex: 1, alignItems: 'flex-end' },
  title: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
  sub: { color: '#A7A3C2', fontSize: 12 },
  list: { padding: 14, flexGrow: 1 },
  none: { color: '#A7A3C2', textAlign: 'center', marginTop: 60 },
  day: { alignSelf: 'center', color: '#A7A3C2', fontSize: 12, backgroundColor: '#15112E', borderRadius: 14, borderWidth: 1, borderColor: '#2A2550', paddingHorizontal: 14, paddingVertical: 4, marginVertical: 8, overflow: 'hidden' },
  bubble: { maxWidth: '82%', borderRadius: 18, borderWidth: 1, paddingHorizontal: 14, paddingVertical: 8, marginVertical: 5 },
  mine: { alignSelf: 'flex-end', backgroundColor: '#2E1A52', borderColor: '#8B4BD8', boxShadow: '0 0 10px #8B1CFF66' },
  theirs: { alignSelf: 'flex-start', backgroundColor: '#191530', borderColor: '#2F2955' },
  body: { color: '#FFFFFF', fontSize: 15, textAlign: 'right', lineHeight: 23 },
  meta: { flexDirection: 'row', alignItems: 'center', gap: 4, marginTop: 2 },
  time: { color: '#A7A3C2', fontSize: 11 },
  bar: { paddingHorizontal: 10, paddingVertical: 8 },
  pill: { flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: 56, borderRadius: 28, borderWidth: 1, borderColor: '#2F2955', backgroundColor: '#15112E', paddingLeft: 14, paddingRight: 6, paddingVertical: 4 },
  input: { flex: 1, maxHeight: 110, color: '#FFFFFF', fontSize: 15, textAlign: 'right' },
  send: { width: 46, height: 46, borderRadius: 23, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 12px #8B1CFF' },
});
