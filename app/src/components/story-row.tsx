import { Ionicons } from '@expo/vector-icons';
import { LinearGradient } from 'expo-linear-gradient';
import { useEffect } from 'react';
import { ActivityIndicator, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import PersonAvatar from './person-avatar';
import { usePosts } from './posts';
import { addStory, loadStories, openStories, useStories } from './stories';
import { useTab } from './tabs-state';

function Ring({ url, fresh }: { url?: string | null; fresh: boolean }) {
  return (
    <LinearGradient colors={fresh ? ['#4FA3FF', '#8B1CFF', '#E04BFF'] : ['#35305C', '#35305C']} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={s.ring}>
      <View style={s.inner}><PersonAvatar url={url} size={56} /></View>
    </LinearGradient>
  );
}

export default function StoryRow() {
  const { stories, me, myAvatar, uploading, seen } = useStories();
  const { following, loading } = usePosts();
  const tab = useTab();

  useEffect(() => { if (tab === 'index' && !loading) loadStories(); }, [tab, loading]);

  const mine = stories.filter((story) => story.user_id === me);
  const others = [...new Set(stories.map((story) => story.user_id))].filter((id) => id !== me && following.includes(id));
  const fresh = (id: string) => stories.some((story) => story.user_id === id && !seen.includes(story.id));

  return (
    <ScrollView horizontal showsHorizontalScrollIndicator={false} style={s.flip} contentContainerStyle={s.row}>
      <View style={[s.item, s.flip]}>
        <Pressable onPress={() => (mine.length ? openStories(me) : addStory())} accessibilityLabel="my story">
          {mine.length
            ? <Ring url={myAvatar} fresh={fresh(me)} />
            : <View style={s.empty}><PersonAvatar url={myAvatar} size={60} /></View>}
        </Pressable>
        <Pressable style={s.plus} onPress={addStory} hitSlop={10} accessibilityLabel="add story">
          {uploading ? <ActivityIndicator size="small" color="#FFFFFF" /> : <Ionicons name="add" size={16} color="#FFFFFF" />}
        </Pressable>
        <Text style={s.name}>قصتك</Text>
      </View>
      {others.map((id) => {
        const person = stories.find((story) => story.user_id === id)?.profiles;
        return (
          <Pressable key={id} style={[s.item, s.flip]} onPress={() => openStories(id)}>
            <Ring url={person?.avatar_url} fresh={fresh(id)} />
            <Text style={s.name} numberOfLines={1}>{person?.username || 'REVO'}</Text>
          </Pressable>
        );
      })}
    </ScrollView>
  );
}

const s = StyleSheet.create({
  flip: { transform: [{ scaleX: -1 }] },
  row: { paddingHorizontal: 12, paddingVertical: 10, gap: 14 },
  item: { alignItems: 'center', width: 68, gap: 4 },
  ring: { width: 66, height: 66, borderRadius: 33, padding: 2.5 },
  inner: { flex: 1, borderRadius: 31, backgroundColor: '#05031A', alignItems: 'center', justifyContent: 'center' },
  empty: { width: 66, height: 66, alignItems: 'center', justifyContent: 'center' },
  plus: { position: 'absolute', top: 44, right: 0, width: 24, height: 24, borderRadius: 12, backgroundColor: '#8B1CFF', borderWidth: 2, borderColor: '#05031A', alignItems: 'center', justifyContent: 'center' },
  name: { color: '#FFFFFF', fontSize: 11 },
});
