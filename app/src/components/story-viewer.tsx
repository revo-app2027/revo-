import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, Alert, Animated, Easing, Image, KeyboardAvoidingView, Modal, Pressable, StyleSheet, Text, TextInput, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { sendMessage } from './chats';
import PersonAvatar from './person-avatar';
import { closeStories, deleteStory, markSeen, Story, toggleStoryLike, useStories } from './stories';

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');
const DURATION = 5000;

function ago(iso: string) {
  const minutes = Math.floor((Date.now() - new Date(iso).getTime()) / 60000);
  if (minutes < 1) return 'الآن';
  if (minutes < 60) return `منذ ${minutes} د`;
  const hours = Math.floor(minutes / 60);
  if (hours === 1) return 'منذ ساعة';
  if (hours === 2) return 'منذ ساعتين';
  return `منذ ${hours} ${hours <= 10 ? 'ساعات' : 'ساعة'}`;
}

function Player({ list, me }: { list: Story[]; me: string }) {
  const insets = useSafeAreaInsets();
  const [index, setIndex] = useState(0);
  const [loaded, setLoaded] = useState('');
  const [held, setHeld] = useState(false);
  const [typing, setTyping] = useState(false);
  const [asking, setAsking] = useState(false);
  const [text, setText] = useState('');
  const [progress] = useState(() => new Animated.Value(0));
  const position = useRef(0);
  const story = list[Math.min(index, list.length - 1)];
  const mine = story.user_id === me;
  const liked = story.story_likes.some((l) => l.user_id === me);
  const paused = held || typing || asking || text !== '' || loaded !== story.id;

  function show(next: number) {
    if (next >= list.length) return closeStories();
    position.current = 0;
    progress.setValue(0);
    setIndex(Math.max(0, next));
  }

  useEffect(() => {
    const id = progress.addListener(({ value }) => { position.current = value; });
    return () => progress.removeListener(id);
  }, []);

  useEffect(() => { markSeen(story.id); }, [story.id]);

  // شريط الوقت، بيوقف وأنت كابس أو عم تكتب
  useEffect(() => {
    if (paused) return;
    const run = Animated.timing(progress, { toValue: 1, duration: DURATION * (1 - position.current), easing: Easing.linear, useNativeDriver: false });
    run.start(({ finished }) => { if (finished) show(index + 1); });
    return () => run.stop();
  }, [paused, index, story.id]);

  function confirmDelete() {
    setAsking(true);
    Alert.alert('حذف القصة', 'متأكد؟', [
      { text: 'إلغاء', style: 'cancel', onPress: () => setAsking(false) },
      {
        text: 'حذف', style: 'destructive', onPress: () => {
          position.current = 0;
          progress.setValue(0);
          setAsking(false);
          deleteStory(story);
        },
      },
    ], { cancelable: false });
  }

  async function reply() {
    const body = text.trim();
    if (!body) return soon();
    try {
      await sendMessage(story.user_id, `ردّ على قصتك: ${body}`);
      setText('');
      Alert.alert('تم', 'وصل ردك برسالة خاصة');
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    }
  }

  const person = story.profiles;
  const official = person?.username === 'revo' || person?.username === 'revo_official';

  return (
    <KeyboardAvoidingView behavior="padding" style={[s.screen, { paddingTop: insets.top + 8, paddingBottom: insets.bottom + 8 }]}>
      <View style={s.bars}>
        {list.map((item, i) => (
          <View key={item.id} style={s.track}>
            {i < index && <View style={s.fill} />}
            {i === index && <Animated.View style={[s.fill, { width: progress.interpolate({ inputRange: [0, 1], outputRange: ['0%', '100%'] }) }]} />}
          </View>
        ))}
      </View>

      <View style={s.top}>
        <PersonAvatar url={person?.avatar_url} size={46} />
        <View style={s.names}>
          <View style={s.nameRow}>
            <Text style={s.name} numberOfLines={1}>{person?.name || person?.username || 'مستخدم REVO'}</Text>
            {official && <MaterialCommunityIcons name="check-decagram" size={18} color="#8B4BFF" />}
          </View>
          <Text style={s.time}>{ago(story.created_at)}</Text>
        </View>
        <Pressable onPress={soon} hitSlop={8}><Ionicons name="volume-mute-outline" size={26} color="#FFFFFF" /></Pressable>
        <Pressable onPress={closeStories} hitSlop={10} accessibilityLabel="close"><Ionicons name="close" size={32} color="#FFFFFF" /></Pressable>
      </View>

      <View style={s.stage}>
        <Image key={story.id} source={{ uri: story.image_url }} style={s.image} resizeMode="contain" onLoadEnd={() => setLoaded(story.id)} onLoad={() => setLoaded(story.id)} />
        {loaded !== story.id && <ActivityIndicator color="#8B1CFF" style={s.spinner} />}
        <View style={s.zones}>
          {[-1, 1].map((step) => (
            <Pressable key={step} style={{ flex: 1 }} accessibilityLabel={step > 0 ? 'next' : 'previous'}
              onPress={() => show(index + step)} onLongPress={() => setHeld(true)} onPressOut={() => setHeld(false)} />
          ))}
        </View>
      </View>

      {mine ? (
        <View style={s.bottom}>
          <View style={s.likes}>
            <Ionicons name="heart" size={22} color="#B26BFF" />
            <Text style={s.name}>{story.story_likes.length}</Text>
          </View>
          <Pressable style={s.delete} onPress={confirmDelete} accessibilityLabel="delete story">
            <Ionicons name="trash-outline" size={20} color="#FF6B81" />
            <Text style={s.deleteText}>حذف القصة</Text>
          </Pressable>
        </View>
      ) : (
        <View style={s.bottom}>
          <Pressable onPress={reply} hitSlop={8} accessibilityLabel="send reply">
            <Ionicons name="paper-plane-outline" size={30} color="#FFFFFF" />
          </Pressable>
          <Pressable onPress={() => toggleStoryLike(story)} hitSlop={8} accessibilityLabel="like story">
            <Ionicons name={liked ? 'heart' : 'heart-outline'} size={32} color="#B26BFF" />
          </Pressable>
          <View style={s.pill}>
            <TextInput style={s.input} placeholder="أرسل ردًا..." placeholderTextColor="#A7A3C2" value={text} onChangeText={setText}
              onFocus={() => setTyping(true)} onBlur={() => setTyping(false)} maxLength={1000} onSubmitEditing={reply} returnKeyType="send" />
            <Ionicons name="happy-outline" size={26} color="#A7A3C2" />
          </View>
        </View>
      )}
    </KeyboardAvoidingView>
  );
}

export default function StoryViewer() {
  const { viewing, stories, me } = useStories();
  const list = stories.filter((story) => story.user_id === viewing);

  // إذا انحذفت آخر قصة بيسكر
  useEffect(() => { if (viewing && list.length === 0) closeStories(); }, [viewing, list.length]);

  return (
    <Modal visible={list.length > 0} animationType="fade" onRequestClose={closeStories}>
      {list.length > 0 ? <Player key={viewing} list={list} me={me} /> : null}
    </Modal>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#0A0718' },
  bars: { flexDirection: 'row', gap: 5, paddingHorizontal: 12 },
  track: { flex: 1, height: 3, borderRadius: 2, backgroundColor: '#35305C', overflow: 'hidden' },
  fill: { width: '100%', height: 3, backgroundColor: '#B26BFF' },
  top: { flexDirection: 'row-reverse', alignItems: 'center', gap: 12, paddingHorizontal: 12, paddingVertical: 10 },
  names: { flex: 1, alignItems: 'flex-end' },
  nameRow: { flexDirection: 'row-reverse', alignItems: 'center', gap: 6 },
  name: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
  time: { color: '#A7A3C2', fontSize: 12 },
  stage: { flex: 1, borderRadius: 16, overflow: 'hidden' },
  image: { width: '100%', height: '100%' },
  spinner: { position: 'absolute', alignSelf: 'center', top: '50%' },
  zones: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, flexDirection: 'row' },
  bottom: { flexDirection: 'row', alignItems: 'center', gap: 14, paddingHorizontal: 12, paddingTop: 10 },
  pill: { flex: 1, flexDirection: 'row-reverse', alignItems: 'center', gap: 8, height: 52, borderRadius: 26, borderWidth: 1, borderColor: '#2F2955', backgroundColor: '#15112E', paddingHorizontal: 14 },
  input: { flex: 1, minWidth: 0, color: '#FFFFFF', textAlign: 'right' },
  likes: { flexDirection: 'row', alignItems: 'center', gap: 6, paddingHorizontal: 8 },
  delete: { flex: 1, flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'center', gap: 8, height: 50, borderRadius: 25, borderWidth: 1.5, borderColor: '#FF6B81' },
  deleteText: { color: '#FF6B81', fontSize: 15, fontWeight: '700' },
});
