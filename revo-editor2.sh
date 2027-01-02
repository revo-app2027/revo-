#!/bin/bash
set -e
test -f app/src/components/overlays.tsx || { echo "❌ شغّل الأمر من مجلد revo-"; exit 1; }
echo "⏳ عم نزل الخطوط..."
(cd app && npm install @expo-google-fonts/lalezar@^0.4.1 @expo-google-fonts/reem-kufi@^0.4.2 @expo-google-fonts/aref-ruqaa@^0.4.1 @expo-google-fonts/amiri@^0.4.1)
cat > 'app/src/components/overlays.tsx' <<'REVO_EOF'
import { Amiri_700Bold } from '@expo-google-fonts/amiri/700Bold';
import { ArefRuqaa_700Bold } from '@expo-google-fonts/aref-ruqaa/700Bold';
import { Cairo_800ExtraBold } from '@expo-google-fonts/cairo/800ExtraBold';
import { Lalezar_400Regular } from '@expo-google-fonts/lalezar/400Regular';
import { ReemKufi_700Bold } from '@expo-google-fonts/reem-kufi/700Bold';
import { Rye_400Regular } from '@expo-google-fonts/rye/400Regular';
import { useFonts } from 'expo-font';
import { useEffect, useRef, useState } from 'react';
import { PanResponder, StyleProp, StyleSheet, Text, TextStyle, View } from 'react-native';

// نص أو ملصق فوق الفيديو. المكان والحجم نسبة من عرض وطول الفيديو
export type Overlay = {
  id: number; text: string; x: number; y: number; size: number; color: string; sticker: boolean; start: number; end: number;
  font?: number; bg?: string; align?: 'left' | 'center' | 'right';
};

export const fonts = [
  ['عادي', undefined], ['القاهرة', 'Cairo_800ExtraBold'], ['لاليزار', 'Lalezar_400Regular'], ['كوفي', 'ReemKufi_700Bold'],
  ['رقعة', 'ArefRuqaa_700Bold'], ['أميري', 'Amiri_700Bold'], ['Western', 'Rye_400Regular'],
] as const;

export const useOverlayFonts = () => useFonts({ Amiri_700Bold, ArefRuqaa_700Bold, Cairo_800ExtraBold, Lalezar_400Regular, ReemKufi_700Bold, Rye_400Regular });

// شكل النص (نفسه بالمحرر وبشاشة الكتابة وبالريلز)
export function textStyle(item: Pick<Overlay, 'color' | 'font' | 'bg' | 'align' | 'sticker'>, size: number): StyleProp<TextStyle> {
  const family = fonts[item.font ?? 0]?.[1];
  return [
    { fontSize: size, lineHeight: size * 1.5, color: item.color, textAlign: item.align ?? 'center' },
    family ? { fontFamily: family } : { fontWeight: '800' as const },
    !item.sticker && !item.bg && s.shadow,
  ];
}

type Props = {
  items: Overlay[];
  time: number;
  width: number;
  height: number;
  selected?: number;
  onMove?: (id: number, x: number, y: number) => void;
  onSelect?: (id: number) => void;
};

const clamp = (v: number) => Math.min(0.97, Math.max(0.03, v));

function Item({ item, width, height, selected, onMove, onSelect }: Omit<Props, 'items' | 'time' | 'selected'> & { item: Overlay; selected: boolean }) {
  const [drag, setDrag] = useState({ x: 0, y: 0 });
  const live = useRef({ item, width, height, onMove, onSelect });
  useEffect(() => { live.current = { item, width, height, onMove, onSelect }; });
  const [pan] = useState(() => PanResponder.create({
    onStartShouldSetPanResponder: () => true,
    onPanResponderTerminationRequest: () => false,
    onPanResponderMove: (_, g) => setDrag({ x: g.dx, y: g.dy }),
    onPanResponderRelease: (_, g) => {
      const now = live.current;
      setDrag({ x: 0, y: 0 });
      if (Math.abs(g.dx) + Math.abs(g.dy) < 6) return now.onSelect?.(now.item.id);
      now.onMove?.(now.item.id, clamp(now.item.x + g.dx / now.width), clamp(now.item.y + g.dy / now.height));
    },
  }));
  const font = item.size * width;

  return (
    <View pointerEvents="box-none" style={[s.row, { width, left: item.x * width - width / 2 + drag.x, top: item.y * height - font * 0.75 + drag.y }]}>
      <View {...(onMove ? pan.panHandlers : {})} pointerEvents={onMove ? 'auto' : 'none'}
        style={[s.box, !!item.bg && { backgroundColor: item.bg }, selected && s.selected]}>
        <Text style={textStyle(item, font)}>{item.text}</Text>
      </View>
    </View>
  );
}

export default function Overlays({ items, time, width, height, selected, onMove, onSelect }: Props) {
  useOverlayFonts();
  if (!width || !Array.isArray(items)) return null;
  return (
    <View pointerEvents="box-none" style={StyleSheet.absoluteFill}>
      {items.filter((o) => o.id === selected || (time >= o.start && time <= o.end + 0.05)).map((o) => (
        <Item key={o.id} item={o} width={width} height={height} selected={o.id === selected} onMove={onMove} onSelect={onSelect} />
      ))}
    </View>
  );
}

const s = StyleSheet.create({
  row: { position: 'absolute', alignItems: 'center', direction: 'ltr' },
  box: { maxWidth: '92%', paddingHorizontal: 8, borderWidth: 1.5, borderColor: 'transparent', borderRadius: 10 },
  selected: { borderColor: '#4FA3FF' },
  shadow: { textShadowColor: 'rgba(0,0,0,0.85)', textShadowRadius: 6, textShadowOffset: { width: 0, height: 1 } },
});
REVO_EOF
cat > 'app/src/components/video-editor.tsx' <<'REVO_EOF'
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { useEventListener } from 'expo';
import { useVideoPlayer, VideoThumbnail, VideoView } from 'expo-video';
import { useEffect, useState } from 'react';
import { ActivityIndicator, Alert, KeyboardAvoidingView, Modal, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Overlays, { Overlay } from './overlays';
import { closeDraft, Draft, Edit, publishReel, useReels } from './reels-store';
import { go } from './tabs-state';
import TextEditor, { newText, TextDraft } from './text-editor';
import Timeline, { PPS } from './timeline';

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');
const clamp = (v: number, min: number, max: number) => Math.min(max, Math.max(min, v));
const stickers = ['😂', '😍', '🔥', '❤️', '💙', '👏', '😎', '🥳', '😢', '😡', '👑', '✨', '⭐', '💯', '👍', '🙏', '🎉', '🎵', '📍', '⚡'];

type Tool = { label: string; icon: keyof typeof MaterialCommunityIcons.glyphMap; press: () => void; on?: boolean; off?: boolean };

export default function VideoEditor() {
  const { draft } = useReels();
  return draft ? <Editor key={draft.uri} draft={draft} /> : null;
}

function Editor({ draft }: { draft: Draft }) {
  const [duration, setDuration] = useState(draft.duration);
  const [history, setHistory] = useState<{ past: Edit[]; now: Edit; future: Edit[] }>(
    { past: [], now: { start: 0, end: draft.duration, speed: 1, muted: false, overlays: [] }, future: [] });
  const [mode, setMode] = useState<'first' | 'edit'>('first');
  const [time, setTime] = useState(0);
  const [playing, setPlaying] = useState(true);
  const [frames, setFrames] = useState<VideoThumbnail[]>([]);
  const [area, setArea] = useState({ width: 0, height: 0 });
  const [panel, setPanel] = useState(false);
  const [sharing, setSharing] = useState(false);
  const [caption, setCaption] = useState('');
  const [busy, setBusy] = useState(false);
  const [selected, setSelected] = useState(0);
  const [writing, setWriting] = useState<TextDraft | null>(null);
  const [picking, setPicking] = useState(false);
  const edit = history.now;
  const stageWidth = Math.min(area.width, (area.height * 9) / 16);
  const stageHeight = (stageWidth * 16) / 9;

  const player = useVideoPlayer(draft.uri, (p) => {
    p.timeUpdateEventInterval = 0.05;
    p.play();
  });

  const seek = (t: number) => { player.currentTime = t; setTime(t); };

  useEventListener(player, 'playingChange', ({ isPlaying }) => setPlaying(isPlaying));
  useEventListener(player, 'timeUpdate', ({ currentTime }) => {
    if (!player.playing) return;
    if (edit.end && currentTime >= edit.end - 0.03) { player.currentTime = edit.start; player.play(); }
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

  // الجديد بيبدأ من محل المؤشر ومدته 3 ثواني، وبتطوله بإصبعك
  function add(values: Omit<Overlay, 'id' | 'x' | 'y' | 'start' | 'end'>) {
    if (edit.overlays.length >= 10) return Alert.alert('', 'الحد 10 نصوص وملصقات');
    const id = Date.now();
    // من الشاشة الأولى بيضل طول الفيديو
    const start = mode === 'first' ? 0 : clamp(time, 0, Math.max(0, duration - 1));
    const end = mode === 'first' ? duration : Math.min(duration, start + 3);
    commit({ ...edit, overlays: [...edit.overlays, { id, x: 0.5, y: 0.45, start, end, ...values }] });
    setSelected(id);
    setPanel(false);
  }

  function write(id = 0) {
    player.pause();
    setWriting(newText(edit.overlays.find((o) => o.id === id)));
  }

  function finishWriting() {
    if (!writing) return;
    const { id, ...values } = writing;
    setWriting(null);
    const text = values.text.trim();
    if (!text) return;
    if (id) change(id, { ...values, text });
    else add({ ...values, text, sticker: false });
  }

  function remove() {
    commit({ ...edit, overlays: edit.overlays.filter((o) => o.id !== selected) });
    setSelected(0);
  }

  function repeat() {
    if (!chosen) return;
    if (edit.overlays.length >= 10) return Alert.alert('', 'الحد 10 نصوص وملصقات');
    const id = Date.now();
    commit({ ...edit, overlays: [...edit.overlays, { ...chosen, id, y: Math.min(0.95, chosen.y + 0.08) }] });
    setSelected(id);
  }

  // بيقسم النص لقطعتين عند المؤشر
  function split() {
    if (!chosen) return;
    if (time < chosen.start + 0.3 || time > chosen.end - 0.3) return Alert.alert('', 'حط المؤشر الأبيض بنص شريط النص');
    if (edit.overlays.length >= 10) return Alert.alert('', 'الحد 10 نصوص وملصقات');
    const id = Date.now();
    commit({ ...edit, overlays: [...edit.overlays.map((o) => (o.id === chosen.id ? { ...o, end: time } : o)), { ...chosen, id, start: time }] });
    setSelected(id);
  }

  function toggle() {
    if (playing) return player.pause();
    if (time < edit.start || time >= edit.end - 0.1) seek(edit.start);
    player.play();
  }

  function openEditor() {
    setMode('edit');
    setSelected(0);
    player.pause();
  }

  const share = () => { player.pause(); setSelected(0); setSharing(true); };

  const leave = () => {
    if (busy) return;
    if (writing) return setWriting(null);
    if (picking) return setPicking(false);
    if (sharing) return setSharing(false);
    if (mode === 'edit') { setSelected(0); setPanel(false); return setMode('first'); }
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

  const openStickers = () => { player.pause(); setPicking(true); };

  const firstTools: Tool[] = [
    { label: 'مقطع\nصوتي', icon: 'music-note-plus', press: soon },
    { label: 'نص', icon: 'format-letter-case', press: () => write() },
    { label: 'التعليق\nالصوتي', icon: 'microphone-outline', press: soon },
    { label: 'الشروح\nالتوضيحية', icon: 'closed-caption-outline', press: soon },
    { label: 'ملصقات', icon: 'sticker-emoji', press: openStickers },
    { label: 'تراكب', icon: 'picture-in-picture-bottom-right', press: soon },
  ];
  const editTools: Tool[] = chosen
    ? [
      { label: 'حذف', icon: 'trash-can-outline', press: remove },
      { label: 'تعديل', icon: 'pencil-outline', press: () => write(chosen.id), off: chosen.sticker },
      { label: 'تقسيم', icon: 'arrow-split-vertical', press: split },
      { label: 'تكرار', icon: 'content-copy', press: repeat },
      { label: 'نص', icon: 'format-letter-case', press: () => write() },
    ]
    : [
      { label: 'نص', icon: 'format-letter-case', press: () => write() },
      { label: 'ملصقات', icon: 'sticker-emoji', press: openStickers },
      { label: 'تعديلات', icon: 'tune-variant', press: () => setPanel(!panel), on: panel },
      { label: 'صوت', icon: 'microphone-outline', press: soon },
      { label: 'الفلاتر', icon: 'circle-multiple-outline', press: soon },
      { label: 'تأثيرات', icon: 'auto-fix', press: soon },
    ];

  const toolButton = (tool: Tool) => (
    <Pressable key={tool.label} style={[s.tool, tool.off && s.off]} onPress={tool.press} disabled={tool.off}>
      <View style={[s.toolIcon, tool.on && s.chipOn]}>
        <MaterialCommunityIcons name={tool.icon} size={24} color={tool.on ? '#FFFFFF' : '#4FA3FF'} />
      </View>
      <Text style={s.toolText}>{tool.label}</Text>
    </Pressable>
  );

  const preview = (
    <View style={s.stage} onLayout={(e) => setArea({ width: e.nativeEvent.layout.width, height: e.nativeEvent.layout.height })}>
      {stageWidth > 0 && (
        <Pressable style={[s.preview, { width: stageWidth, height: stageHeight }]} onPress={() => (selected ? setSelected(0) : toggle())}>
          <VideoView player={player} style={StyleSheet.absoluteFill} contentFit="contain" nativeControls={false} surfaceType="textureView" />
          <Overlays items={edit.overlays} time={time} width={stageWidth} height={stageHeight}
            selected={selected} onSelect={(id) => { if (mode === 'first' && !edit.overlays.find((o) => o.id === id)?.sticker) write(id); setSelected(id); setPanel(false); }}
            onMove={(id, x, y) => { change(id, { x, y }); setSelected(id); }} />
        </Pressable>
      )}
    </View>
  );

  return (
    <Modal visible animationType="slide" onRequestClose={leave}>
      <SafeAreaView style={s.screen}>
        {mode === 'first' ? (
          <>
            {preview}
            <Pressable style={[s.round, s.close]} onPress={leave} accessibilityLabel="back">
              <Ionicons name="close" size={26} color="#FFFFFF" />
            </Pressable>
            {chosen?.sticker && (
              <Pressable style={s.removeSticker} onPress={remove}>
                <Ionicons name="trash-outline" size={18} color="#FF6B81" />
                <Text style={s.chipText}>حذف الملصق</Text>
              </Pressable>
            )}
            <Pressable style={s.up} onPress={openEditor} accessibilityLabel="open editor">
              <Ionicons name="chevron-up" size={28} color="#FFFFFF" />
            </Pressable>
            <ScrollView horizontal style={s.toolbar} contentContainerStyle={s.tools} showsHorizontalScrollIndicator={false}>
              {firstTools.map(toolButton)}
            </ScrollView>
            <View style={s.bottom}>
              <Pressable style={[s.big, s.secondary]} onPress={openEditor}>
                <Text style={s.publishText}>تعديل الفيديو</Text>
              </Pressable>
              <Pressable style={s.big} onPress={share}>
                <Text style={s.publishText}>التالي  →</Text>
              </Pressable>
            </View>
          </>
        ) : (
          <>
            <View style={s.top}>
              <Pressable style={s.round} onPress={share} accessibilityLabel="next">
                <Ionicons name="arrow-forward" size={24} color="#FFFFFF" />
              </Pressable>
              <Pressable style={s.round} onPress={leave} accessibilityLabel="collapse">
                <Ionicons name="chevron-down" size={26} color="#FFFFFF" />
              </Pressable>
            </View>
            {preview}
            <View style={s.controls}>
              <View style={s.history}>
                <Pressable style={[s.small, !history.future.length && s.off]} onPress={redo} accessibilityLabel="redo">
                  <Ionicons name="arrow-redo" size={20} color="#FFFFFF" />
                </Pressable>
                <Pressable style={[s.small, !history.past.length && s.off]} onPress={undo} accessibilityLabel="undo">
                  <Ionicons name="arrow-undo" size={20} color="#FFFFFF" />
                </Pressable>
              </View>
              <Text style={s.clock}>{Math.max(0, time - edit.start).toFixed(1)}s <Text style={s.dim}>/ {Math.max(0, edit.end - edit.start).toFixed(1)}s</Text></Text>
              <Pressable style={s.play} onPress={toggle} accessibilityLabel="play">
                <Ionicons name={playing ? 'pause' : 'play'} size={22} color="#FFFFFF" />
              </Pressable>
            </View>

            <Timeline edit={edit} duration={duration} time={time} selected={selected} frames={frames}
              onPause={() => player.pause()} onSeek={seek} onCommit={commit} onSelect={(id) => { setSelected(id); setPanel(false); }}
              onText={() => write()} onSoon={soon} />

            {panel && !chosen && (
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

            <View style={s.editBar}>
              <ScrollView horizontal style={s.toolbar} contentContainerStyle={s.tools} showsHorizontalScrollIndicator={false}>
                {editTools.map(toolButton)}
              </ScrollView>
              {chosen && (
                <Pressable style={s.backTool} onPress={() => setSelected(0)} accessibilityLabel="unselect">
                  <Ionicons name="chevron-back" size={28} color="#FFFFFF" />
                </Pressable>
              )}
            </View>
          </>
        )}

        {writing && <TextEditor draft={writing} stageWidth={stageWidth} onChange={setWriting} onDone={finishWriting} />}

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
  top: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 18, paddingVertical: 6 },
  round: { width: 42, height: 42, borderRadius: 21, backgroundColor: 'rgba(16,26,46,0.85)', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 10px #1C73FF55' },
  close: { position: 'absolute', top: 48, right: 14 },
  title: { color: '#FFFFFF', fontSize: 18, fontWeight: '800', textAlign: 'center' },
  stage: { flex: 1, minHeight: 120, alignItems: 'center', justifyContent: 'center', marginVertical: 4 },
  preview: { borderRadius: 16, borderWidth: 1.5, borderColor: '#1C73FF', overflow: 'hidden', backgroundColor: '#000000', boxShadow: '0 0 16px #1C73FF66' },
  up: { alignSelf: 'center', paddingHorizontal: 20 },
  bottom: { flexDirection: 'row', justifyContent: 'space-between', paddingHorizontal: 16, paddingVertical: 12 },
  big: { height: 50, borderRadius: 25, paddingHorizontal: 30, backgroundColor: '#1C73FF', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 12px #1C73FF77' },
  secondary: { backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', boxShadow: 'none' },
  removeSticker: { alignSelf: 'center', flexDirection: 'row-reverse', alignItems: 'center', gap: 6, paddingVertical: 4 },
  clock: { color: '#4BC3FF', fontSize: 15, fontWeight: '800' },
  dim: { color: '#7C879F', fontWeight: '400' },
  controls: { height: 46, flexDirection: 'row', alignItems: 'center', justifyContent: 'center' },
  history: { position: 'absolute', left: 14, flexDirection: 'row', gap: 8 },
  small: { width: 36, height: 36, borderRadius: 18, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  off: { opacity: 0.35 },
  play: { position: 'absolute', right: 14, width: 40, height: 40, borderRadius: 20, borderWidth: 1.5, borderColor: '#1C73FF', backgroundColor: '#101A2E', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 10px #1C73FF77' },
  panel: { flexDirection: 'row', justifyContent: 'center', gap: 10, paddingTop: 8 },
  chip: { minWidth: 52, height: 34, borderRadius: 17, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  chipOn: { backgroundColor: '#1C73FF', borderColor: '#4FA3FF' },
  chipText: { color: '#FFFFFF', fontSize: 13, fontWeight: '700' },
  editBar: { flexDirection: 'row', alignItems: 'flex-start' },
  backTool: { width: 48, height: 60, marginTop: 8, alignItems: 'center', justifyContent: 'center' },
  toolbar: { flexGrow: 0, flexShrink: 1, marginTop: 8 },
  tools: { paddingHorizontal: 8, gap: 5, flexGrow: 1, justifyContent: 'center' },
  tool: { width: 56, alignItems: 'center', gap: 4 },
  toolIcon: { width: 50, height: 48, borderRadius: 14, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  toolText: { color: '#FFFFFF', fontSize: 10.5, textAlign: 'center' },
  shade: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, justifyContent: 'flex-end', backgroundColor: 'rgba(0, 0, 0, 0.55)' },
  sheet: { backgroundColor: '#0D1421', borderTopLeftRadius: 24, borderTopRightRadius: 24, borderTopWidth: 1.5, borderColor: '#1C73FF', padding: 18, gap: 12 },
  stickers: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'center', gap: 14 },
  sticker: { fontSize: 38 },
  input: { minHeight: 80, backgroundColor: '#050B18', color: '#FFFFFF', borderRadius: 14, borderWidth: 1, borderColor: '#2B3B5C', padding: 14, textAlign: 'right', textAlignVertical: 'top' },
  publish: { height: 50, borderRadius: 14, backgroundColor: '#1C73FF', alignItems: 'center', justifyContent: 'center' },
  publishText: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
  note: { color: '#A3ADC2', fontSize: 12.5, textAlign: 'center' },
});
REVO_EOF
cat > 'app/src/components/text-editor.tsx' <<'REVO_EOF'
import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { ComponentRef, useEffect, useRef, useState } from 'react';
import { Keyboard, KeyboardAvoidingView, PanResponder, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { fonts, Overlay, textStyle, useOverlayFonts } from './overlays';

export type TextDraft = { id: number; text: string; color: string; size: number; font: number; bg: string; align: 'left' | 'center' | 'right' };

const colors = ['#FFFFFF', '#000000', '#1C73FF', '#4BC3FF', '#3DDC97', '#FFD23F', '#FF8A3D', '#FF3B6B', '#E04BFF', '#8B5CF6'];
const tabs = [['keyboard', 'keyboard-outline'], ['font', 'format-font'], ['color', 'palette'], ['bg', 'format-color-fill'], ['align', 'format-align-center']] as const;
const titles = { font: 'الخط', color: 'لون الخط', bg: 'خلفية الخط', align: 'المحاذاة' };
const aligns = ['left', 'center', 'right'] as const;
const MIN = 0.04;
const MAX = 0.17;
const TRACK = 180;

type Props = { draft: TextDraft; stageWidth: number; onChange: (draft: TextDraft) => void; onDone: () => void };

export default function TextEditor({ draft, stageWidth, onChange, onDone }: Props) {
  useOverlayFonts();
  const [tab, setTab] = useState<(typeof tabs)[number][0]>('keyboard');
  const input = useRef<ComponentRef<typeof TextInput>>(null);
  const latest = useRef({ draft, onChange });
  useEffect(() => { latest.current = { draft, onChange }; });

  function open(next: typeof tab) {
    setTab(next);
    if (next === 'keyboard') { input.current?.blur(); setTimeout(() => input.current?.focus(), 50); }
    else Keyboard.dismiss();
  }

  // سحب المؤشر لفوق بيكبّر الخط
  const [slider] = useState(() => {
    let from = 0;
    return PanResponder.create({
      onStartShouldSetPanResponder: () => true,
      onPanResponderTerminationRequest: () => false,
      onPanResponderGrant: () => { from = latest.current.draft.size; },
      onPanResponderMove: (_, g) => {
        const size = Math.min(MAX, Math.max(MIN, from - (g.dy / TRACK) * (MAX - MIN)));
        latest.current.onChange({ ...latest.current.draft, size });
      },
    });
  });

  const swatches = (key: 'color' | 'bg') => (
    <ScrollView horizontal contentContainerStyle={s.options} keyboardShouldPersistTaps="always" showsHorizontalScrollIndicator={false}>
      {key === 'bg' && (
        <Pressable style={[s.dot, s.none, !draft.bg && s.dotOn]} onPress={() => onChange({ ...draft, bg: '' })} accessibilityLabel="no background">
          <Ionicons name="close" size={18} color="#FFFFFF" />
        </Pressable>
      )}
      {colors.map((color) => (
        <Pressable key={color} accessibilityLabel={key + ' ' + color} onPress={() => onChange({ ...draft, [key]: color })}
          style={[s.dot, { backgroundColor: color }, draft[key] === color && s.dotOn]} />
      ))}
    </ScrollView>
  );

  return (
    <KeyboardAvoidingView behavior="padding" style={s.screen}>
      <Pressable style={s.done} onPress={onDone} hitSlop={12} accessibilityLabel="text done">
        <Text style={s.doneText}>تم</Text>
      </Pressable>

      <View style={s.middle}>
        <View style={[s.box, !!draft.bg && { backgroundColor: draft.bg }]}>
          <TextInput ref={input} autoFocus multiline maxLength={80} placeholder="اكتب..." placeholderTextColor="#A3ADC2"
            style={[textStyle({ ...draft, sticker: false }, draft.size * stageWidth), s.input]}
            value={draft.text} onChangeText={(text) => onChange({ ...draft, text })} onFocus={() => setTab('keyboard')} />
        </View>
        <View style={s.slider} {...slider.panHandlers} accessibilityLabel="size">
          <View style={s.track} />
          <View style={[s.knob, { top: ((MAX - draft.size) / (MAX - MIN)) * TRACK }]} />
        </View>
      </View>

      <View style={s.panel}>
        <View style={s.tabs}>
          {tabs.map(([name, icon]) => (
            <Pressable key={name} style={[s.tab, tab === name && s.tabOn]} onPress={() => open(name)} accessibilityLabel={'tab ' + name}>
              <MaterialCommunityIcons name={icon} size={24} color="#FFFFFF" />
            </Pressable>
          ))}
        </View>

        {tab !== 'keyboard' && (
          <View style={s.body}>
            <View style={s.head}>
              <Pressable style={s.ok} onPress={() => open('keyboard')}><Text style={s.okText}>تم</Text></Pressable>
              <Text style={s.title}>{titles[tab]}</Text>
            </View>
            {tab === 'font' && (
              <ScrollView horizontal contentContainerStyle={s.options} showsHorizontalScrollIndicator={false}>
                {fonts.map(([label, family], i) => (
                  <Pressable key={label} style={[s.chip, draft.font === i && s.chipOn]} onPress={() => onChange({ ...draft, font: i })}>
                    <Text style={[s.chipText, family ? { fontFamily: family } : { fontWeight: '800' }]}>{label}</Text>
                  </Pressable>
                ))}
              </ScrollView>
            )}
            {tab === 'color' && swatches('color')}
            {tab === 'bg' && swatches('bg')}
            {tab === 'align' && (
              <View style={[s.options, { justifyContent: 'center' }]}>
                {aligns.map((align) => (
                  <Pressable key={align} style={[s.chip, draft.align === align && s.chipOn]} onPress={() => onChange({ ...draft, align })} accessibilityLabel={'align ' + align}>
                    <MaterialCommunityIcons name={`format-align-${align}`} size={24} color="#FFFFFF" />
                  </Pressable>
                ))}
              </View>
            )}
          </View>
        )}
      </View>
    </KeyboardAvoidingView>
  );
}

export const newText = (o?: Overlay): TextDraft => ({
  id: o?.id ?? 0, text: o?.text ?? '', color: o?.color ?? '#FFFFFF', size: o?.size ?? 0.085, font: o?.font ?? 0, bg: o?.bg ?? '', align: o?.align ?? 'center',
});

const s = StyleSheet.create({
  screen: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, backgroundColor: 'rgba(3, 7, 16, 0.82)', direction: 'ltr' },
  done: { alignSelf: 'flex-start', paddingHorizontal: 20, paddingVertical: 12 },
  doneText: { color: '#FFFFFF', fontSize: 18, fontWeight: '800' },
  middle: { flex: 1, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 44 },
  box: { maxWidth: '100%', borderRadius: 10, paddingHorizontal: 8 },
  input: { minWidth: 120, padding: 0 },
  slider: { position: 'absolute', right: 6, width: 36, height: TRACK + 22, alignItems: 'center' },
  track: { position: 'absolute', top: 11, height: TRACK, width: 3, borderRadius: 2, backgroundColor: 'rgba(255,255,255,0.4)' },
  knob: { position: 'absolute', width: 22, height: 22, borderRadius: 11, backgroundColor: '#FFFFFF' },
  panel: { backgroundColor: '#0D1421', borderTopLeftRadius: 22, borderTopRightRadius: 22, borderTopWidth: 1.5, borderColor: '#1C73FF', paddingVertical: 10, gap: 10 },
  tabs: { flexDirection: 'row', justifyContent: 'space-around', paddingHorizontal: 10 },
  tab: { width: 48, height: 44, borderRadius: 12, alignItems: 'center', justifyContent: 'center' },
  tabOn: { backgroundColor: '#1C2A47' },
  body: { gap: 12, paddingBottom: 6 },
  head: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 16 },
  title: { color: '#FFFFFF', fontSize: 15, fontWeight: '800' },
  ok: { backgroundColor: '#1C73FF', borderRadius: 16, paddingHorizontal: 20, paddingVertical: 6 },
  okText: { color: '#FFFFFF', fontSize: 14, fontWeight: '800' },
  options: { flexDirection: 'row', gap: 12, paddingHorizontal: 16, alignItems: 'center', flexGrow: 1 },
  chip: { minWidth: 60, height: 48, paddingHorizontal: 14, borderRadius: 14, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  chipOn: { backgroundColor: '#1C73FF', borderColor: '#4FA3FF' },
  chipText: { color: '#FFFFFF', fontSize: 17 },
  dot: { width: 34, height: 34, borderRadius: 17, borderWidth: 1.5, borderColor: '#2B3B5C' },
  dotOn: { borderWidth: 3.5, borderColor: '#4FA3FF' },
  none: { alignItems: 'center', justifyContent: 'center' },
});
REVO_EOF
cat > 'app/src/components/timeline.tsx' <<'REVO_EOF'
import { Ionicons } from '@expo/vector-icons';
import { Image } from 'expo-image';
import { VideoThumbnail } from 'expo-video';
import { useEffect, useRef, useState } from 'react';
import { PanResponder, Pressable, StyleSheet, Text, View } from 'react-native';
import { Overlay } from './overlays';
import { Edit } from './reels-store';

export const PPS = 27; // عرض الثانية بالخط الزمني
const clamp = (v: number, min: number, max: number) => Math.min(max, Math.max(min, v));

type Move = { start: () => void; move: (seconds: number) => void; end: (seconds: number) => void };

// كل شي بينسحب بالخط الزمني بيستعمل هيدا
function useDrag(handlers: Move) {
  const live = useRef(handlers);
  useEffect(() => { live.current = handlers; });
  const [pan] = useState(() => PanResponder.create({
    onStartShouldSetPanResponder: () => true,
    onPanResponderTerminationRequest: () => false,
    onPanResponderGrant: () => live.current.start(),
    onPanResponderMove: (_, g) => live.current.move(g.dx / PPS),
    onPanResponderRelease: (_, g) => live.current.end(Math.abs(g.dx) < 4 ? 0 : g.dx / PPS),
  }));
  return pan.panHandlers;
}

// شريط النص: بينسحب كله، أو من طرفيه ليطول ويقصر
function Bar({ item, left, selected, duration, onSelect, onHold, onChange }: {
  item: Overlay; left: number; selected: boolean; duration: number;
  onSelect: () => void; onHold: () => void; onChange: (start: number, end: number, done: boolean) => void;
}) {
  const first = useRef({ start: item.start, end: item.end });
  const grab = () => { first.current = { start: item.start, end: item.end }; onHold(); };
  const values = (side: 'start' | 'end' | 'all', by: number): [number, number] => {
    const { start, end } = first.current;
    if (side === 'start') return [clamp(start + by, 0, end - 0.5), end];
    if (side === 'end') return [start, clamp(end + by, start + 0.5, duration)];
    const shift = clamp(by, -start, duration - end);
    return [start + shift, end + shift];
  };
  const handlers = (side: 'start' | 'end' | 'all'): Move => ({
    start: grab,
    move: (by) => onChange(...values(side, by), false),
    end: (by) => { onChange(...values(side, by), true); if (!by) onSelect(); },
  });
  const body = useDrag(handlers('all'));
  const head = useDrag(handlers('start'));
  const tail = useDrag(handlers('end'));
  const width = Math.max(14, (item.end - item.start) * PPS);

  return (
    <>
      <View {...body} style={[s.bar, { left, width }, selected && s.barOn]} accessibilityLabel={'bar ' + item.text}>
        <Text style={s.barText} numberOfLines={1}>{item.text}</Text>
      </View>
      {selected && (
        <>
          <View {...head} style={[s.grab, { left: left - 28 }]} accessibilityLabel="text start">
            <View style={[s.knob, s.knobStart]}><View style={s.grip} /></View>
          </View>
          <View {...tail} style={[s.grab, { left: left + width - 8 }]} accessibilityLabel="text end">
            <View style={[s.knob, s.knobEnd]}><Ionicons name="chevron-forward" size={13} color="#FFFFFF" /></View>
          </View>
        </>
      )}
    </>
  );
}

// النصوص اللي ما بتتقاطع بتقعد بنفس السطر
function lanes(items: Overlay[]) {
  const rows: Overlay[][] = [];
  [...items].sort((a, b) => a.start - b.start || a.id - b.id).forEach((item) => {
    const row = rows.find((r) => r.every((o) => item.start >= o.end - 0.01 || item.end <= o.start + 0.01));
    if (row) row.push(item);
    else rows.push([item]);
  });
  return rows;
}

type Props = {
  edit: Edit;
  duration: number;
  time: number;
  selected: number;
  frames: VideoThumbnail[];
  onPause: () => void;
  onSeek: (time: number) => void;
  onCommit: (edit: Edit) => void;
  onSelect: (id: number) => void;
  onText: () => void;
  onSoon: () => void;
};

export default function Timeline({ edit: saved, duration, time, selected, frames, onPause, onSeek, onCommit, onSelect, onText, onSoon }: Props) {
  const [width, setWidth] = useState(0);
  // أثناء السحب الخط الزمني بيوقف بمحله
  const [held, setHeld] = useState<{ edit: Edit; at: number } | null>(null);
  const edit = held?.edit ?? saved;
  const at = held?.at ?? time;
  const x = width / 2 - at * PPS;
  const total = duration * PPS;
  const marks = Array.from({ length: Math.floor(duration) + 4 }, (_, i) => i);

  const from = useRef(0);
  const scrub = useDrag({
    start: () => { from.current = time; onPause(); },
    move: (by) => onSeek(clamp(from.current - by, 0, duration)),
    end: () => {},
  });

  const hold = () => { onPause(); setHeld({ edit: saved, at: time }); };

  const first = useRef(saved);
  const trim = (side: 'start' | 'end'): Move => {
    const value = (by: number) => (side === 'start'
      ? clamp(first.current.start + by, 0, first.current.end - 1)
      : clamp(first.current.end + by, first.current.start + 1, duration));
    return {
      start: () => { first.current = saved; hold(); },
      move: (by) => { const v = value(by); onSeek(v); setHeld((h) => h && { ...h, edit: { ...first.current, [side]: v } }); },
      end: (by) => {
        const v = value(by);
        setHeld(null);
        if (v !== first.current[side]) onCommit({ ...first.current, [side]: v });
        onSeek(v);
      },
    };
  };
  const trimStart = useDrag(trim('start'));
  const trimEnd = useDrag(trim('end'));

  const change = (id: number) => (start: number, end: number, done: boolean) => {
    const next = { ...saved, overlays: saved.overlays.map((o) => (o.id === id ? { ...o, start, end } : o)) };
    if (!done) return setHeld((h) => h && { ...h, edit: next });
    setHeld(null);
    const old = saved.overlays.find((o) => o.id === id);
    if (old && (old.start !== start || old.end !== end)) { onCommit(next); onSelect(id); }
  };

  // أقصى شي 3 أسطر، وسطر النص المختار دايماً منهم
  const rows = lanes(saved.overlays);
  const chosenRow = rows.findIndex((r) => r.some((o) => o.id === selected));
  const firstRow = clamp(chosenRow - 2, 0, Math.max(0, rows.length - 3));
  const visible = rows.slice(firstRow, firstRow + 3);

  return (
    <View style={s.timeline} onLayout={(e) => setWidth(e.nativeEvent.layout.width)} {...scrub}>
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
        <View {...trimStart} accessibilityLabel="trim start" style={[s.grab, s.tall, { left: x + edit.start * PPS - 28 }]}>
          <View style={[s.knob, s.knobStart, s.trim]}><View style={s.grip} /></View>
        </View>
        <View {...trimEnd} accessibilityLabel="trim end" style={[s.grab, s.tall, { left: x + edit.end * PPS - 8 }]}>
          <View style={[s.knob, s.knobEnd, s.trim]}><View style={s.grip} /></View>
        </View>
        <Pressable style={s.add} onPress={onSoon} accessibilityLabel="add clip">
          <Ionicons name="add" size={22} color="#FFFFFF" />
        </Pressable>
      </View>
      <Pressable style={s.lane} onPress={onSoon}>
        <Text style={s.laneText}>+   إضافة مقطع صوتي  ♫</Text>
      </Pressable>
      {visible.length === 0 && (
        <Pressable style={s.lane} onPress={onText}>
          <Text style={s.laneText}>+   إضافة نص  T</Text>
        </Pressable>
      )}
      {visible.map((row) => (
        <View key={row[0].id} style={s.lane}>
          {row.map((original) => {
            const item = edit.overlays.find((o) => o.id === original.id) ?? original;
            return (
              <Bar key={item.id} item={item} left={x + item.start * PPS} selected={item.id === selected} duration={duration}
                onSelect={() => onSelect(item.id)} onHold={hold} onChange={change(item.id)} />
            );
          })}
        </View>
      ))}
      <View pointerEvents="none" style={[s.playhead, { left: width / 2 - 1 }]} />
    </View>
  );
}

const s = StyleSheet.create({
  timeline: { borderTopWidth: 1, borderColor: '#1B2435', overflow: 'hidden', paddingBottom: 4 },
  ruler: { height: 24 },
  mark: { position: 'absolute', top: 5, width: 32, textAlign: 'center', color: '#7C879F', fontSize: 11 },
  track: { height: 50, backgroundColor: '#0D1421' },
  strip: { position: 'absolute', top: 2, height: 46, flexDirection: 'row', overflow: 'hidden', backgroundColor: '#17233C' },
  cut: { position: 'absolute', top: 0, bottom: 0, backgroundColor: 'rgba(5, 11, 24, 0.75)' },
  selection: { position: 'absolute', top: 0, height: 50, borderWidth: 2, borderColor: '#1C73FF', borderRadius: 8 },
  add: { position: 'absolute', right: 10, top: 8, width: 34, height: 34, borderRadius: 8, backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', alignItems: 'center', justifyContent: 'center' },
  lane: { height: 34, marginTop: 5, backgroundColor: '#0D1421', justifyContent: 'center', alignItems: 'center' },
  laneText: { color: '#4FA3FF', fontSize: 13 },
  bar: { position: 'absolute', left: 0, top: 2, height: 30, borderRadius: 7, backgroundColor: '#2552A8', justifyContent: 'center', paddingHorizontal: 8 },
  barOn: { backgroundColor: '#1C73FF', borderWidth: 2, borderColor: '#7FD4FF' },
  barText: { color: '#FFFFFF', fontSize: 12, fontWeight: '700', textAlign: 'left' },
  grab: { position: 'absolute', top: 0, width: 36, height: 34, paddingHorizontal: 8, justifyContent: 'center' },
  tall: { height: 50 },
  knob: { width: 16, height: 30, borderRadius: 5, backgroundColor: '#4BC3FF', alignItems: 'center', justifyContent: 'center' },
  knobStart: { alignSelf: 'flex-end' },
  knobEnd: { alignSelf: 'flex-start' },
  trim: { backgroundColor: '#1C73FF' },
  grip: { width: 2, height: 12, backgroundColor: '#FFFFFF' },
  playhead: { position: 'absolute', top: 18, bottom: 0, width: 2, backgroundColor: '#FFFFFF' },
});
REVO_EOF
git add app/src app/package.json app/package-lock.json
git rm -q --ignore-unmatch revo-editor2.sh
git commit -qm "reels editor: preview screen, manual text timeline, text styles"
echo "✅ تم التحديث"
