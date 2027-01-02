import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { useEventListener } from 'expo';
import { Image } from 'expo-image';
import { useVideoPlayer, VideoThumbnail, VideoView } from 'expo-video';
import { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, Alert, KeyboardAvoidingView, Modal, PanResponder, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Overlays, { Overlay } from './overlays';
import { closeDraft, Draft, Edit, publishReel, useReels } from './reels-store';
import { go } from './tabs-state';

const PPS = 27; // عرض الثانية بالخط الزمني
const BLUE = '#1C73FF';
const LIGHT = '#4FA3FF';
const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');
const clamp = (v: number, min: number, max: number) => Math.min(max, Math.max(min, v));
const clock = (t: number) => `${Math.floor(t / 60)}:${String(Math.floor(t % 60)).padStart(2, '0')}`;

const colors = ['#FFFFFF', '#000000', '#4FA3FF', '#FFD23F', '#FF3B6B', '#3DDC97', '#E04BFF'];
const sizes = [['صغير', 0.055], ['وسط', 0.08], ['كبير', 0.115]] as const;
const stickers = ['😂', '😍', '🔥', '❤️', '💙', '👏', '😎', '🥳', '😢', '😡', '👑', '✨', '⭐', '💯', '👍', '🙏', '🎉', '🎵', '📍', '⚡'];

const tools = [
  ['مؤثرات\nصوتية', 'music'], ['نص', 'format-letter-case'], ['صوت', 'microphone-outline'], ['الشروح', 'closed-caption-outline'],
  ['تراكيب', 'dice-multiple-outline'], ['ملصقات', 'sticker-emoji'], ['تأثيرات', 'auto-fix'], ['الفلاتر', 'circle-multiple-outline'], ['تعديلات', 'tune-variant'],
] as const;

export default function VideoEditor() {
  const { draft } = useReels();
  return draft ? <Editor key={draft.uri} draft={draft} /> : null;
}

function Editor({ draft }: { draft: Draft }) {
  const [duration, setDuration] = useState(draft.duration);
  const [history, setHistory] = useState<{ past: Edit[]; now: Edit; future: Edit[] }>(
    { past: [], now: { start: 0, end: draft.duration, speed: 1, muted: false, overlays: [] }, future: [] });
  const [dragging, setDragging] = useState<{ edit: Edit; at: number } | null>(null);
  const [time, setTime] = useState(0);
  const [playing, setPlaying] = useState(true);
  const [frames, setFrames] = useState<VideoThumbnail[]>([]);
  const [width, setWidth] = useState(0);
  const [box, setBox] = useState(0);
  const [panel, setPanel] = useState(false);
  const [sharing, setSharing] = useState(false);
  const [caption, setCaption] = useState('');
  const [busy, setBusy] = useState(false);
  const [selected, setSelected] = useState(0);
  const [writing, setWriting] = useState<{ id: number; text: string; color: string; size: number } | null>(null);
  const [picking, setPicking] = useState(false);
  const [stageWidth, setStageWidth] = useState(0);
  const edit = dragging?.edit ?? history.now;

  const player = useVideoPlayer(draft.uri, (p) => {
    p.timeUpdateEventInterval = 0.05;
    p.play();
  });

  const seek = (t: number) => { player.currentTime = t; setTime(t); };

  useEventListener(player, 'playingChange', ({ isPlaying }) => setPlaying(isPlaying));
  useEventListener(player, 'timeUpdate', ({ currentTime }) => {
    if (dragging) return;
    if (player.playing && edit.end && currentTime >= edit.end - 0.03) { player.currentTime = edit.start; player.play(); }
    setTime(currentTime);
  });
  useEventListener(player, 'playToEnd', () => { seek(edit.start); player.play(); });
  useEventListener(player, 'sourceLoad', async ({ duration: length }) => {
    if (!length) return;
    setDuration(length);
    // لو الهاتف ما أعطى المدة وقت الاختيار
    setHistory((h) => (h.now.end ? h : { ...h, now: { ...h.now, end: length } }));
    const count = clamp(Math.ceil((length * PPS) / 36), 1, 30);
    try {
      setFrames(await player.generateThumbnailsAsync(
        Array.from({ length: count }, (_, i) => (i * length) / count), { maxWidth: 240 }));
    } catch {
      // الخط الزمني بيشتغل حتى بدون صور
    }
  });

  useEffect(() => {
    player.muted = edit.muted;
    player.playbackRate = edit.speed;
  }, [player, edit.muted, edit.speed]);

  const commit = (next: Edit) => setHistory((h) => ({ past: [...h.past, h.now], now: next, future: [] }));
  const undo = () => setHistory((h) => (h.past.length ? { past: h.past.slice(0, -1), now: h.past[h.past.length - 1], future: [h.now, ...h.future] } : h));
  const redo = () => setHistory((h) => (h.future.length ? { past: [...h.past, h.now], now: h.future[0], future: h.future.slice(1) } : h));

  const chosen = edit.overlays.find((o) => o.id === selected);
  const change = (id: number, values: Partial<Overlay>) =>
    commit({ ...edit, overlays: edit.overlays.map((o) => (o.id === id ? { ...o, ...values } : o)) });

  function add(values: Pick<Overlay, 'text' | 'size' | 'color' | 'sticker'>) {
    if (edit.overlays.length >= 10) return Alert.alert('', 'الحد 10 نصوص وملصقات');
    const id = Date.now();
    commit({ ...edit, overlays: [...edit.overlays, { id, x: 0.5, y: 0.45, start: 0, end: duration, ...values }] });
    setSelected(id);
    setPanel(false);
  }

  function write(id = 0) {
    player.pause();
    const old = edit.overlays.find((o) => o.id === id);
    setWriting(old ? { id, text: old.text, color: old.color, size: old.size } : { id: 0, text: '', color: '#FFFFFF', size: 0.08 });
  }

  function finishWriting() {
    if (!writing) return;
    const { id, text, color, size } = writing;
    setWriting(null);
    if (!text.trim()) return;
    if (id) change(id, { text: text.trim(), color, size });
    else add({ text: text.trim(), color, size, sticker: false });
  }

  function toggle() {
    if (playing) return player.pause();
    if (time < edit.start || time >= edit.end - 0.1) seek(edit.start);
    player.play();
  }

  // أحدث القيم لأوامر السحب
  const live = useRef({ time, edit, duration, player, commit });
  useEffect(() => { live.current = { time, edit, duration, player, commit }; });

  const [scrub] = useState(() => {
    let from = 0;
    return PanResponder.create({
      onStartShouldSetPanResponder: () => true,
      onPanResponderTerminationRequest: () => false,
      onPanResponderGrant: () => { from = live.current.time; live.current.player.pause(); },
      onPanResponderMove: (_, g) => {
        const t = clamp(from - g.dx / PPS, 0, live.current.duration);
        live.current.player.currentTime = t;
        setTime(t);
      },
    });
  });

  const [handles] = useState(() => (['start', 'end'] as const).map((side) => {
    let first: Edit;
    let next: Edit;
    return PanResponder.create({
      onStartShouldSetPanResponder: () => true,
      onPanResponderTerminationRequest: () => false,
      onPanResponderGrant: () => {
        first = next = live.current.edit;
        live.current.player.pause();
        setDragging({ edit: first, at: live.current.time });
      },
      onPanResponderMove: (_, g) => {
        const value = side === 'start'
          ? clamp(first.start + g.dx / PPS, 0, first.end - 1)
          : clamp(first.end + g.dx / PPS, first.start + 1, live.current.duration);
        next = { ...first, [side]: value };
        live.current.player.currentTime = value;
        setDragging((d) => d && { ...d, edit: next });
      },
      onPanResponderRelease: () => {
        setDragging(null);
        if (next[side] !== first[side]) live.current.commit(next);
        live.current.player.currentTime = next[side];
        setTime(next[side]);
      },
    });
  }));

  const leave = () => {
    if (busy) return;
    if (writing) return setWriting(null);
    if (picking) return setPicking(false);
    if (sharing) return setSharing(false);
    Alert.alert('تجاهل الفيديو؟', 'رح تخسر التعديلات', [
      { text: 'متابعة التعديل', style: 'cancel' },
      { text: 'تجاهل', style: 'destructive', onPress: closeDraft },
    ]);
  };

  async function send() {
    setBusy(true);
    player.pause();
    try {
      const index = duration ? Math.floor((edit.start / duration) * frames.length) : 0;
      await publishReel(draft, edit, duration, caption, frames[index] ?? null);
      closeDraft();
      go('reels');
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
      setBusy(false);
    }
  }

  const head = dragging?.at ?? time;
  const x = width / 2 - head * PPS; // موضع بداية الفيديو على الشاشة
  const total = duration * PPS;
  const marks = Array.from({ length: Math.floor(duration) + 4 }, (_, i) => i);

  return (
    <Modal visible animationType="slide" onRequestClose={leave}>
      <SafeAreaView style={s.screen}>
        <View style={s.top}>
          <Pressable style={s.round} onPress={leave} accessibilityLabel="back">
            <Ionicons name="arrow-forward" size={24} color="#FFFFFF" />
          </Pressable>
          <Text style={s.title}>✨ REVO | محرر الفيديو</Text>
          <Pressable style={s.round} onPress={() => { player.pause(); setSharing(true); }} accessibilityLabel="done">
            <Ionicons name="checkmark" size={26} color="#FFFFFF" />
          </Pressable>
        </View>

        <View style={s.stage} onLayout={(e) => setBox(e.nativeEvent.layout.height)}>
          {box > 0 && (
            <Pressable style={[s.preview, { height: box, width: (box * 9) / 16 }]} onPress={toggle} onLayout={(e) => setStageWidth(e.nativeEvent.layout.width)}>
              <VideoView player={player} style={StyleSheet.absoluteFill} contentFit="contain" nativeControls={false} surfaceType="textureView" />
              <Overlays items={edit.overlays} time={time} width={stageWidth} height={(stageWidth * 16) / 9}
                selected={selected} onSelect={(id) => { setSelected(id); setPanel(false); }}
                onMove={(id, x, y) => { change(id, { x, y }); setSelected(id); }} />
            </Pressable>
          )}
        </View>
        <Text style={s.clock}>
          {clock(clamp(time - edit.start, 0, edit.end - edit.start))}
          <Text style={s.dim}> / {clock(edit.end - edit.start)}</Text>
        </Text>

        <View style={s.controls}>
          <View style={s.history}>
            <Pressable style={[s.small, !history.past.length && s.off]} onPress={undo} accessibilityLabel="undo">
              <Ionicons name="arrow-undo" size={20} color="#FFFFFF" />
            </Pressable>
            <Pressable style={[s.small, !history.future.length && s.off]} onPress={redo} accessibilityLabel="redo">
              <Ionicons name="arrow-redo" size={20} color="#FFFFFF" />
            </Pressable>
          </View>
          <Pressable style={s.play} onPress={toggle} accessibilityLabel="play">
            <Ionicons name={playing ? 'pause' : 'play'} size={24} color="#FFFFFF" />
          </Pressable>
        </View>

        <View style={s.timeline} onLayout={(e) => setWidth(e.nativeEvent.layout.width)} {...scrub.panHandlers}>
          <View style={s.ruler}>
            {marks.map((i) => (
              <Text key={i} style={[s.mark, { left: x + i * PPS - 16 }]}>{i % 2 ? `${i}s` : '•'}</Text>
            ))}
          </View>
          <View style={s.track}>
            <View style={[s.strip, { left: x, width: total }]}>
              {frames.map((frame, i) => <Image key={i} source={frame} style={{ width: total / frames.length, height: '100%' }} contentFit="cover" />)}
              <View style={[s.cut, { left: 0, width: edit.start * PPS }]} />
              <View style={[s.cut, { left: edit.end * PPS, right: 0 }]} />
            </View>
            <View pointerEvents="none" style={[s.selection, { left: x + edit.start * PPS, width: (edit.end - edit.start) * PPS }]} />
            {handles.map((handle, i) => (
              <View key={i} {...handle.panHandlers} accessibilityLabel={i ? 'trim end' : 'trim start'}
                style={[s.grab, { left: x + (i ? edit.end : edit.start) * PPS - (i ? 8 : 28) }]}>
                <View style={[s.handle, { alignSelf: i ? 'flex-start' : 'flex-end' }]}><View style={s.grip} /></View>
              </View>
            ))}
            <Pressable style={s.add} onPress={soon} accessibilityLabel="add clip">
              <Ionicons name="add" size={22} color="#FFFFFF" />
            </Pressable>
          </View>
          <Pressable style={s.lane} onPress={soon}>
            <Text style={s.laneText}>+   إضافة مقطع صوتي  ♫</Text>
          </Pressable>
          <Pressable style={s.lane} onPress={() => write()}>
            {chosen && <View pointerEvents="none" style={[s.span, { left: x + chosen.start * PPS, width: Math.max(4, (chosen.end - chosen.start) * PPS) }]} />}
            <Text style={s.laneText}>+   إضافة نص  T</Text>
          </Pressable>
          <View pointerEvents="none" style={[s.playhead, { left: width / 2 - 1 }]} />
        </View>

        {chosen && (
          <View style={s.panel}>
            {!chosen.sticker && <Pressable style={s.option} onPress={() => write(chosen.id)}><Text style={s.chipText}>تعديل</Text></Pressable>}
            <Pressable style={s.option} onPress={() => change(chosen.id, { start: Math.max(0, Math.min(time, chosen.end - 0.5)) })}>
              <Text style={s.chipText}>يبدأ هون</Text>
            </Pressable>
            <Pressable style={s.option} onPress={() => change(chosen.id, { end: Math.min(duration, Math.max(time, chosen.start + 0.5)) })}>
              <Text style={s.chipText}>ينتهي هون</Text>
            </Pressable>
            <Pressable style={s.option} accessibilityLabel="remove overlay" onPress={() => { commit({ ...edit, overlays: edit.overlays.filter((o) => o.id !== chosen.id) }); setSelected(0); }}>
              <Ionicons name="trash-outline" size={18} color="#FF6B81" />
            </Pressable>
            <Pressable style={[s.option, s.chipOn]} accessibilityLabel="unselect" onPress={() => setSelected(0)}>
              <Ionicons name="checkmark" size={18} color="#FFFFFF" />
            </Pressable>
          </View>
        )}

        {panel && (
          <View style={s.panel}>
            {[0.5, 1, 1.5, 2].map((speed) => (
              <Pressable key={speed} style={[s.chip, edit.speed === speed && s.chipOn]} onPress={() => edit.speed !== speed && commit({ ...edit, speed })}>
                <Text style={s.chipText}>{speed}x</Text>
              </Pressable>
            ))}
            <Pressable style={[s.chip, edit.muted && s.chipOn]} onPress={() => commit({ ...edit, muted: !edit.muted })} accessibilityLabel="mute">
              <Ionicons name={edit.muted ? 'volume-mute' : 'volume-high'} size={18} color="#FFFFFF" />
            </Pressable>
          </View>
        )}

        <ScrollView horizontal style={s.toolbar} contentContainerStyle={s.tools} showsHorizontalScrollIndicator={false}>
          {tools.map(([label, icon], i) => {
            const adjust = i === tools.length - 1;
            return (
              <Pressable key={icon} style={s.tool} onPress={adjust ? () => { setSelected(0); setPanel(!panel); }
                : icon === 'format-letter-case' ? () => write()
                : icon === 'sticker-emoji' ? () => { player.pause(); setPicking(true); }
                : soon}>
                <View style={[s.toolIcon, adjust && panel && s.chipOn]}>
                  <MaterialCommunityIcons name={icon} size={24} color={adjust && panel ? '#FFFFFF' : LIGHT} />
                </View>
                <Text style={s.toolText}>{label}</Text>
              </Pressable>
            );
          })}
        </ScrollView>

        {writing && (
          <KeyboardAvoidingView behavior="padding" style={s.shade}>
            <View style={s.sheet}>
              <TextInput style={[s.input, { color: writing.color === '#000000' ? '#FFFFFF' : writing.color, textAlign: 'center', fontSize: 20 }]} autoFocus multiline maxLength={80}
                placeholder="اكتب..." placeholderTextColor="#A3ADC2" value={writing.text} onChangeText={(text) => setWriting({ ...writing, text })} />
              <View style={s.row}>
                {colors.map((color) => (
                  <Pressable key={color} accessibilityLabel={'color ' + color} onPress={() => setWriting({ ...writing, color })}
                    style={[s.dot, { backgroundColor: color }, writing.color === color && s.dotOn]} />
                ))}
              </View>
              <View style={s.row}>
                {sizes.map(([label, size]) => (
                  <Pressable key={label} style={[s.option, writing.size === size && s.chipOn]} onPress={() => setWriting({ ...writing, size })}>
                    <Text style={s.chipText}>{label}</Text>
                  </Pressable>
                ))}
              </View>
              <Pressable style={s.publish} onPress={finishWriting}><Text style={s.publishText}>تم</Text></Pressable>
            </View>
          </KeyboardAvoidingView>
        )}

        {picking && (
          <View style={s.shade}>
            <Pressable style={{ flex: 1 }} onPress={() => setPicking(false)} />
            <View style={[s.sheet, s.stickers]}>
              {stickers.map((text) => (
                <Pressable key={text} onPress={() => { setPicking(false); add({ text, size: 0.18, color: '#FFFFFF', sticker: true }); }}>
                  <Text style={s.sticker}>{text}</Text>
                </Pressable>
              ))}
            </View>
          </View>
        )}

        {sharing && (
          <KeyboardAvoidingView behavior="padding" style={s.shade}>
            <View style={s.sheet}>
              <Text style={s.title}>نشر الريل</Text>
              <TextInput style={s.input} placeholder="اكتب وصف..." placeholderTextColor="#A3ADC2" multiline maxLength={500} value={caption} onChangeText={setCaption} editable={!busy} />
              <Pressable style={s.publish} onPress={send} disabled={busy}>
                {busy ? <ActivityIndicator color="#FFFFFF" /> : <Text style={s.publishText}>نشر</Text>}
              </Pressable>
              {busy
                ? <Text style={s.note}>عم يترفع الفيديو... لا تسكر التطبيق</Text>
                : <Pressable onPress={() => setSharing(false)}><Text style={s.note}>رجوع للتعديل</Text></Pressable>}
            </View>
          </KeyboardAvoidingView>
        )}
      </SafeAreaView>
    </Modal>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#050B18', direction: 'ltr' },
  top: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 18, paddingVertical: 8 },
  round: { width: 42, height: 42, borderRadius: 21, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 10px #1C73FF55' },
  title: { color: '#FFFFFF', fontSize: 18, fontWeight: '800', textAlign: 'center' },
  stage: { flex: 1, alignItems: 'center', marginVertical: 4 },
  preview: { borderRadius: 16, borderWidth: 1.5, borderColor: BLUE, overflow: 'hidden', backgroundColor: '#000000', boxShadow: '0 0 16px #1C73FF88' },
  clock: { color: '#FFFFFF', fontSize: 13, textAlign: 'center', marginTop: 4 },
  dim: { color: '#7C879F' },
  controls: { height: 48, alignItems: 'center', justifyContent: 'center' },
  history: { position: 'absolute', left: 18, flexDirection: 'row', gap: 8 },
  small: { width: 36, height: 36, borderRadius: 18, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  off: { opacity: 0.35 },
  play: { width: 40, height: 40, borderRadius: 20, borderWidth: 1.5, borderColor: BLUE, backgroundColor: '#101A2E', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 10px #1C73FF77' },
  timeline: { borderTopWidth: 1, borderColor: '#1B2435', overflow: 'hidden' },
  ruler: { height: 24 },
  mark: { position: 'absolute', top: 5, width: 32, textAlign: 'center', color: '#7C879F', fontSize: 11 },
  track: { height: 50, backgroundColor: '#0D1421', justifyContent: 'center' },
  strip: { position: 'absolute', top: 2, height: 46, flexDirection: 'row', overflow: 'hidden', backgroundColor: '#17233C' },
  cut: { position: 'absolute', top: 0, bottom: 0, backgroundColor: 'rgba(5, 11, 24, 0.75)' },
  selection: { position: 'absolute', top: 0, height: 50, borderWidth: 2, borderColor: BLUE, borderRadius: 8 },
  grab: { position: 'absolute', top: 0, height: 50, width: 36, justifyContent: 'center', paddingHorizontal: 8 },
  handle: { width: 16, height: 30, borderRadius: 5, backgroundColor: BLUE, alignItems: 'center', justifyContent: 'center' },
  grip: { width: 2, height: 12, backgroundColor: '#FFFFFF' },
  add: { position: 'absolute', right: 10, width: 34, height: 34, borderRadius: 8, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  lane: { height: 34, marginTop: 6, backgroundColor: '#0D1421', borderTopWidth: 1, borderBottomWidth: 1, borderColor: '#1B2435', alignItems: 'center', justifyContent: 'center' },
  laneText: { color: LIGHT, fontSize: 13 },
  playhead: { position: 'absolute', top: 18, bottom: 0, width: 2, backgroundColor: '#FFFFFF' },
  panel: { flexDirection: 'row', justifyContent: 'center', gap: 10, paddingTop: 8 },
  chip: { minWidth: 52, height: 34, borderRadius: 17, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  chipOn: { backgroundColor: BLUE, borderColor: LIGHT },
  option: { height: 34, minWidth: 44, paddingHorizontal: 12, borderRadius: 17, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  span: { position: 'absolute', top: 2, bottom: 2, borderRadius: 6, backgroundColor: 'rgba(28, 115, 255, 0.4)' },
  row: { flexDirection: 'row', justifyContent: 'center', gap: 10 },
  dot: { width: 30, height: 30, borderRadius: 15, borderWidth: 1.5, borderColor: '#2B3B5C' },
  dotOn: { borderWidth: 3, borderColor: '#4FA3FF' },
  stickers: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'center', gap: 14 },
  sticker: { fontSize: 38 },
  chipText: { color: '#FFFFFF', fontSize: 13, fontWeight: '700' },
  toolbar: { flexGrow: 0, marginTop: 8 },
  tools: { paddingHorizontal: 12, gap: 8 },
  tool: { width: 52, alignItems: 'center', gap: 4 },
  toolIcon: { width: 48, height: 48, borderRadius: 14, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  toolText: { color: '#FFFFFF', fontSize: 10.5, textAlign: 'center' },
  shade: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, justifyContent: 'flex-end', backgroundColor: 'rgba(0, 0, 0, 0.55)' },
  sheet: { backgroundColor: '#0D1421', borderTopLeftRadius: 24, borderTopRightRadius: 24, borderTopWidth: 1.5, borderColor: BLUE, padding: 18, gap: 12 },
  input: { minHeight: 80, backgroundColor: '#050B18', color: '#FFFFFF', borderRadius: 14, borderWidth: 1, borderColor: '#2B3B5C', padding: 14, textAlign: 'right', textAlignVertical: 'top' },
  publish: { height: 50, borderRadius: 14, backgroundColor: BLUE, alignItems: 'center', justifyContent: 'center' },
  publishText: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
  note: { color: '#A3ADC2', fontSize: 12.5, textAlign: 'center' },
});
