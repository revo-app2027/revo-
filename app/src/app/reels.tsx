import { Ionicons } from '@expo/vector-icons';
import { useEventListener } from 'expo';
import { Image } from 'expo-image';
import { useVideoPlayer, VideoView } from 'expo-video';
import { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, FlatList, Pressable, Share, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import Overlays from '../components/overlays';
import PersonAvatar from '../components/person-avatar';
import Soundtrack from '../components/soundtrack';
import { openComments, openUser, usePosts } from '../components/posts';
import { confirmRemoveReel, focusReel, loadReels, newReel, Reel, toggleReelLike, toggleReelRepost, toggleReelSave, useReels } from '../components/reels-store';
import { useTab } from '../components/tabs-state';

// الفيديو الظاهر بس هو اللي بيشتغل
function Player({ reel, width, height }: { reel: Reel; width: number; height: number }) {
  const [time, setTime] = useState(reel.trim_start);
  const [paused, setPaused] = useState(false);
  const [ready, setReady] = useState(false);
  const player = useVideoPlayer(reel.video_url, (p) => {
    p.timeUpdateEventInterval = 0.05;
    p.muted = reel.muted;
    p.playbackRate = reel.speed;
    p.currentTime = reel.trim_start;
    p.play();
  });
  const restart = () => { player.currentTime = reel.trim_start; player.play(); };
  useEventListener(player, 'timeUpdate', ({ currentTime }) => {
    if (reel.overlays?.length || reel.audio?.length) setTime(currentTime);
    if (currentTime >= reel.trim_end - 0.03) restart();
  });
  useEventListener(player, 'playToEnd', restart);

  function toggle() {
    if (paused) player.play();
    else player.pause();
    setPaused(!paused);
  }

  return (
    <Pressable style={StyleSheet.absoluteFill} onPress={toggle}>
      <VideoView player={player} style={StyleSheet.absoluteFill} contentFit="contain" nativeControls={false}
        surfaceType="textureView" onFirstFrameRender={() => setReady(true)} />
      <Soundtrack clips={reel.audio} time={time} playing={ready && !paused} speed={reel.speed} />
      <Overlays items={reel.overlays} time={time} width={width} height={height} />
      {!ready && <ActivityIndicator style={s.middle} size="large" color="#4FA3FF" />}
      {paused && <Ionicons style={s.middle} name="play" size={72} color="rgba(255,255,255,0.8)" />}
    </Pressable>
  );
}

export default function Reels() {
  const tab = useTab();
  const insets = useSafeAreaInsets();
  const { reels, me, loading, draft, focus } = useReels();
  const { visiting } = usePosts();
  const [height, setHeight] = useState(0);
  const [width, setWidth] = useState(0);
  const [index, setIndex] = useState(0);
  const list = useRef<FlatList<Reel>>(null);
  // نفس نسبة شاشة المحرر، حتى يضل النص بمحله
  const stageWidth = Math.min(width, (height * 9) / 16);
  const stageHeight = (stageWidth * 16) / 9;
  const visible = tab === 'reels' && !draft && !visiting;

  useEffect(() => { if (tab === 'reels') loadReels(); }, [tab]);

  // لما تفتح ريل من الملف الشخصي
  useEffect(() => {
    const target = reels.findIndex((r) => r.id === focus);
    if (!focus || target < 0 || !height) return;
    list.current?.scrollToOffset({ offset: target * height, animated: false });
    setIndex(target);
    focusReel('');
  }, [focus, reels, height]);

  return (
    <View style={s.screen} onLayout={(e) => { const h = e.nativeEvent.layout.height; if (h) { setHeight(h); setWidth(e.nativeEvent.layout.width); } }}>
      {height > 0 && (
        <FlatList
          ref={list}
          data={reels}
          keyExtractor={(r) => r.id}
          pagingEnabled
          showsVerticalScrollIndicator={false}
          windowSize={3}
          getItemLayout={(_, i) => ({ length: height, offset: height * i, index: i })}
          onScroll={(e) => setIndex(Math.round(e.nativeEvent.contentOffset.y / height))}
          scrollEventThrottle={32}
          refreshing={loading}
          onRefresh={loadReels}
          ListEmptyComponent={
            <View style={[s.empty, { height }]}>
              {loading
                ? <ActivityIndicator size="large" color="#4FA3FF" />
                : <Pressable style={s.emptyBox} onPress={newReel}>
                    <Ionicons name="videocam-outline" size={56} color="#6BA4FF" />
                    <Text style={s.emptyTitle}>لا توجد ريلز بعد</Text>
                    <Text style={s.muted}>اضغط لتنشر أول فيديو</Text>
                  </Pressable>}
            </View>
          }
          renderItem={({ item, index: i }) => {
            const liked = item.reel_likes.some((row) => row.user_id === me);
            return (
              <View style={{ height, backgroundColor: '#000000' }}>
                <View style={[s.stage, { width: stageWidth, height: stageHeight, top: (height - stageHeight) / 2, left: (width - stageWidth) / 2 }]}>
                  {item.cover_url && <Image source={{ uri: item.cover_url }} style={StyleSheet.absoluteFill} contentFit="contain" />}
                  {visible && i === index && <Player reel={item} width={stageWidth} height={stageHeight} />}
                </View>

                <View style={s.side}>
                  <Pressable style={s.action} onPress={() => toggleReelLike(item)} accessibilityLabel="like">
                    <Ionicons name={liked ? 'heart' : 'heart-outline'} size={34} color={liked ? '#FF3B6B' : '#FFFFFF'} />
                    <Text style={s.count}>{item.reel_likes.length}</Text>
                  </Pressable>
                  <Pressable style={s.action} onPress={() => openComments('reel:' + item.id)} accessibilityLabel="comments">
                    <Ionicons name="chatbubble-outline" size={31} color="#FFFFFF" />
                    <Text style={s.count}>{item.reel_comments[0]?.count ?? 0}</Text>
                  </Pressable>
                  <Pressable style={s.action} onPress={() => toggleReelRepost(item)} accessibilityLabel="repost">
                    <Ionicons name="repeat" size={34} color={item.reel_reposts.some((row) => row.user_id === me) ? '#3DDC97' : '#FFFFFF'} />
                    <Text style={s.count}>{item.reel_reposts.length}</Text>
                  </Pressable>
                  <Pressable style={s.action} onPress={() => toggleReelSave(item)} accessibilityLabel="save">
                    <Ionicons name={item.reel_saves.some((row) => row.user_id === me) ? 'bookmark' : 'bookmark-outline'} size={30} color="#FFFFFF" />
                  </Pressable>
                  <Pressable style={s.action} onPress={() => Share.share({ message: item.video_url })} accessibilityLabel="share">
                    <Ionicons name="paper-plane-outline" size={30} color="#FFFFFF" />
                  </Pressable>
                  {item.user_id === me && (
                    <Pressable style={s.action} onPress={() => confirmRemoveReel(item)} accessibilityLabel="delete">
                      <Ionicons name="trash-outline" size={28} color="#FFFFFF" />
                    </Pressable>
                  )}
                </View>

                <View style={s.info} pointerEvents="box-none">
                  <Pressable style={s.who} onPress={() => item.user_id !== me && openUser(item.user_id)}>
                    <PersonAvatar url={item.profiles?.avatar_url} size={38} />
                    <Text style={s.name}>{item.profiles?.username ?? 'مستخدم'}</Text>
                  </Pressable>
                  {item.caption ? (
                    <Text style={s.caption} numberOfLines={3}>
                      {item.caption.split(/(#[^\s#]+)/).map((part, n) => (part.startsWith('#') ? <Text key={n} style={s.hash}>{part}</Text> : part))}
                    </Text>
                  ) : null}
                  {item.tags?.length ? (
                    <View style={s.tags}>
                      {item.tags.map((t) => (
                        <Pressable key={t.id} onPress={() => t.id !== me && openUser(t.id)}><Text style={s.hash}>@{t.name}</Text></Pressable>
                      ))}
                    </View>
                  ) : null}
                  <Text style={s.meta} numberOfLines={1}>
                    {[`♫ ${item.audio_title || 'الصوت الأصلي'}`, item.location && `📍 ${item.location}`, item.ai && '✨ AI',
                      item.audience === 'private' ? '🔒 أنا بس' : item.audience === 'followers' && '👥 للمتابعين'].filter(Boolean).join('   ')}
                  </Text>
                </View>
              </View>
            );
          }}
        />
      )}
      <View style={[s.header, { top: insets.top + 8 }]} pointerEvents="box-none">
        <Text style={s.title}>ريلز</Text>
        <Pressable style={s.plus} onPress={newReel} accessibilityLabel="new reel">
          <Ionicons name="add" size={26} color="#FFFFFF" />
        </Pressable>
      </View>
    </View>
  );
}

const shadow = { textShadowColor: 'rgba(0,0,0,0.8)', textShadowRadius: 6 };
const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#050B18', direction: 'ltr' },
  stage: { position: 'absolute' },
  middle: { position: 'absolute', alignSelf: 'center', top: '45%' },
  header: { position: 'absolute', left: 16, right: 16, flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'space-between', direction: 'ltr' },
  title: { color: '#FFFFFF', fontSize: 24, fontWeight: '800', ...shadow },
  plus: { width: 40, height: 40, borderRadius: 20, backgroundColor: 'rgba(13,20,33,0.7)', borderWidth: 1.5, borderColor: '#1C73FF', alignItems: 'center', justifyContent: 'center' },
  side: { position: 'absolute', left: 12, bottom: 24, gap: 16 },
  action: { alignItems: 'center' },
  count: { color: '#FFFFFF', fontSize: 13, fontWeight: '700', ...shadow },
  info: { position: 'absolute', right: 14, left: 68, bottom: 20, gap: 8, alignItems: 'flex-end' },
  who: { flexDirection: 'row-reverse', alignItems: 'center', gap: 10 },
  name: { color: '#FFFFFF', fontSize: 15, fontWeight: '800', ...shadow },
  caption: { color: '#FFFFFF', fontSize: 13.5, textAlign: 'right', ...shadow },
  hash: { color: '#7FD4FF', fontWeight: '700', ...shadow },
  tags: { flexDirection: 'row-reverse', flexWrap: 'wrap', gap: 8 },
  meta: { color: '#FFFFFF', fontSize: 12.5, textAlign: 'right', ...shadow },
  empty: { alignItems: 'center', justifyContent: 'center', backgroundColor: '#050B18' },
  emptyBox: { alignItems: 'center', gap: 8, padding: 30 },
  emptyTitle: { color: '#FFFFFF', fontSize: 17, fontWeight: '800' },
  muted: { color: '#A3ADC2', fontSize: 13 },
});
