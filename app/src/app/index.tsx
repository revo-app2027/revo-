import { Ionicons } from '@expo/vector-icons';
import { useEffect, useRef, useState } from 'react';
import { Alert, Animated, Image, Pressable, RefreshControl, ScrollView, StyleSheet, Text, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { bigHeart } from '../components/big-heart';
import Header from '../components/header';
import { img } from '../components/icons';
import { confirmRemove, loadPosts, openComments, openNewPost, openUser, Post, toggleLike, toggleRepost, toggleSave, usePosts } from '../components/posts';

const C = { bg: '#05031A', card: '#0D0A24', purple: '#8B1CFF', text: '#FFFFFF', muted: '#A7A3C2' };

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');

// من اليسار إلى اليمين
const stories = [['مميز', img.hCrown], ['أصدقاء', img.hPalm], ['متابعة', img.hHeart], ['REVO', img.hRevo]] as const;

function Card({ post, me }: { post: Post; me: string }) {
  const name = post.profiles?.username || 'مستخدم REVO';
  const mine = post.user_id === me;
  const liked = post.likes.some((l) => l.user_id === me);
  const count = post.comments[0]?.count ?? 0;
  const lastTap = useRef(0);

  const saved = post.saves.some((row) => row.user_id === me);
  const reposted = post.reposts.some((row) => row.user_id === me);
  const [pop] = useState(() => new Animated.Value(0));

  // كبستين على الصورة = لايك + قلب كبير
  function tapPhoto() {
    const now = Date.now();
    if (now - lastTap.current > 300) {
      lastTap.current = now;
      return;
    }
    lastTap.current = 0;
    if (!liked) toggleLike(post);
    pop.setValue(0);
    Animated.sequence([
      Animated.spring(pop, { toValue: 1, friction: 4, tension: 120, useNativeDriver: true }),
      Animated.delay(350),
      Animated.timing(pop, { toValue: 2, duration: 300, useNativeDriver: true }),
    ]).start();
  }
  const heart = {
    opacity: pop.interpolate({ inputRange: [0, 0.2, 1, 2], outputRange: [0, 1, 1, 0], extrapolate: 'clamp' }),
    transform: [
      { translateY: pop.interpolate({ inputRange: [0, 1, 2], outputRange: [0, 0, -120], extrapolate: 'clamp' }) },
      { scale: pop.interpolate({ inputRange: [0, 1, 2], outputRange: [0.2, 1, 0.8] }) },
    ],
  };
  return (
    <View style={s.card}>
      <View style={s.row}>
        <Pressable style={s.author} onPress={() => !mine && openUser(post.user_id)}>
          {post.profiles?.avatar_url
            ? <Image source={{ uri: post.profiles.avatar_url }} style={s.avatar} />
            : <View style={s.avatar}><Ionicons name="person" size={18} color={C.muted} /></View>}
          <Text style={s.bold}>{name}</Text>
        </Pressable>
        {mine && (
          <Pressable onPress={() => confirmRemove(post)} hitSlop={12}>
            <Ionicons name="ellipsis-vertical" size={20} color={C.text} />
          </Pressable>
        )}
      </View>
      <Pressable onPress={tapPhoto}>
        <Image source={{ uri: post.image_url }} style={s.photo} />
        <View style={s.overlay} pointerEvents="none">
          <Animated.Image source={{ uri: bigHeart }} style={[s.bigHeart, heart]} />
        </View>
      </Pressable>
      <View style={s.row}>
        <View style={s.icons}>
          <Pressable onPress={() => toggleLike(post)} hitSlop={8} style={s.action} accessibilityLabel="like">
            <Ionicons name={liked ? 'heart' : 'heart-outline'} size={26} color={liked ? C.purple : C.text} />
            {post.likes.length > 0 && <Text style={s.bold}>{post.likes.length}</Text>}
          </Pressable>
          <Pressable onPress={() => openComments(post.id)} hitSlop={8} style={s.action} accessibilityLabel="comments">
            <Ionicons name="chatbubble-outline" size={24} color={C.text} />
            {count > 0 && <Text style={s.bold}>{count}</Text>}
          </Pressable>
          <Pressable onPress={() => toggleRepost(post)} hitSlop={8} style={s.action} accessibilityLabel="repost">
            <Ionicons name="repeat" size={26} color={reposted ? '#3DDC84' : C.text} />
            {post.reposts.length > 0 && <Text style={s.bold}>{post.reposts.length}</Text>}
          </Pressable>
        </View>
        <Pressable onPress={() => toggleSave(post)} hitSlop={8} accessibilityLabel="save">
          <Ionicons name={saved ? 'bookmark' : 'bookmark-outline'} size={24} color={saved ? '#B26BFF' : C.text} />
        </Pressable>
      </View>
      {post.caption ? <Text style={s.caption}>{post.caption}</Text> : null}
    </View>
  );
}

export default function Home() {
  const { posts, me, loading } = usePosts();

  useEffect(() => { loadPosts(); }, []);

  return (
    <SafeAreaView style={s.screen} edges={['top', 'left', 'right']}>
      <Header
        left={
          <Pressable onPress={soon} hitSlop={10} accessibilityLabel="notifications">
            <Ionicons name="heart-outline" size={30} color={C.text} />
          </Pressable>
        }
        right={
          <Pressable onPress={openNewPost} hitSlop={10} style={s.plus} accessibilityLabel="add">
            <Ionicons name="add" size={22} color={C.text} />
          </Pressable>
        }
      />
      <ScrollView refreshControl={<RefreshControl refreshing={loading} onRefresh={loadPosts} tintColor={C.purple} colors={[C.purple]} progressBackgroundColor={C.card} />}>
        <View style={s.stories}>
          <Pressable style={s.center} onPress={soon}>
            <View style={s.newStory}><Ionicons name="add" size={24} color={C.text} /></View>
            <Text style={s.small}>قصتك</Text>
          </Pressable>
          {stories.map(([name, uri]) => (
            <Pressable key={name} style={s.center} onPress={soon}>
              <Image source={{ uri }} style={s.story} />
              <Text style={s.small}>{name}</Text>
            </Pressable>
          ))}
        </View>
        {posts.map((post) => <Card key={post.id} post={post} me={me} />)}
        {posts.length === 0 && !loading && (
          <Pressable style={s.empty} onPress={openNewPost}>
            <Image source={{ uri: img.camera }} style={s.camera} />
            <Text style={s.bold}>لا توجد منشورات بعد</Text>
            <Text style={s.small}>اضغط لتنشر أول صورة</Text>
          </Pressable>
        )}
      </ScrollView>
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: C.bg },
  plus: { borderWidth: 2, borderColor: C.text, borderRadius: 8, padding: 2 },
  stories: { flexDirection: 'row-reverse', justifyContent: 'space-around', paddingVertical: 10 },
  center: { alignItems: 'center', gap: 4 },
  story: { width: 58, height: 58 },
  newStory: { width: 58, height: 58, borderRadius: 29, borderWidth: 2, borderColor: '#35305C', backgroundColor: C.card, alignItems: 'center', justifyContent: 'center' },
  small: { color: C.text, fontSize: 11 },
  card: { marginBottom: 10 },
  row: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', padding: 12 },
  author: { flexDirection: 'row', alignItems: 'center', gap: 10 },
  avatar: { width: 34, height: 34, borderRadius: 17, borderWidth: 1.5, borderColor: C.purple, alignItems: 'center', justifyContent: 'center' },
  bold: { color: C.text, fontWeight: '700' },
  photo: { width: '100%', aspectRatio: 1 },
  overlay: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, alignItems: 'center', justifyContent: 'center' },
  bigHeart: { width: 120, height: 120 },
  icons: { flexDirection: 'row', alignItems: 'center', gap: 18 },
  action: { flexDirection: 'row', alignItems: 'center', gap: 5 },
  caption: { color: C.text, paddingHorizontal: 12, paddingBottom: 14, textAlign: 'right' },
  empty: { margin: 16, minHeight: 220, alignItems: 'center', justifyContent: 'center', gap: 8, borderRadius: 16, borderWidth: 1, borderStyle: 'dashed', borderColor: '#35305C', backgroundColor: C.card },
  camera: { width: 52, height: 52, tintColor: '#B26BFF' },
});
