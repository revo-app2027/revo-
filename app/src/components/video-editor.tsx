import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { useEventListener } from 'expo';
import * as DocumentPicker from 'expo-document-picker';
import { useVideoPlayer, VideoThumbnail, VideoView } from 'expo-video';
import { useEffect, useState } from 'react';
import { Alert, Modal, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { writeDraft } from './drafts';
import Overlays, { Overlay } from './overlays';
import { closeDraft, Draft, Edit, emptyMeta, Meta, publishReel, useReels } from './reels-store';
import ShareScreen from './share-screen';
import Soundtrack, { audioLength, Clip } from './soundtrack';
import { go } from './tabs-state';
import TextEditor, { newText, TextDraft } from './text-editor';
import Timeline, { PPS } from './timeline';
import VoiceRecorder from './voice-recorder';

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
    { past: [], now: draft.saved?.edit ?? { start: 0, end: draft.duration, speed: 1, muted: false, overlays: [], audio: [] }, future: [] });
  const [mode, setMode] = useState<'first' | 'edit'>('first');
  const [time, setTime] = useState(0);
  const [playing, setPlaying] = useState(true);
  const [frames, setFrames] = useState<VideoThumbnail[]>([]);
  const [area, setArea] = useState({ width: 0, height: 0 });
  const [panel, setPanel] = useState(false);
  const [sharing, setSharing] = useState(false);
  const [meta, setMeta] = useState<Meta>(draft.saved?.meta ?? emptyMeta);
  const [cover, setCover] = useState(-1);
  const [recording, setRecording] = useState(false);
  const [recordAt, setRecordAt] = useState(0);
  const [live, setLive] = useState(false);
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
    player.muted = edit.muted || live;
    player.playbackRate = edit.speed;
  }, [player, edit.muted, edit.speed, live]);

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

  const chosenClip = edit.audio.find((c) => c.id === selected);

  function addClip(clip: Omit<Clip, 'id'>) {
    const id = Date.now();
    commit({ ...edit, audio: [...edit.audio, { id, ...clip }] });
    setSelected(id);
    setPanel(false);
  }

  function room() {
    if (edit.audio.length < 3) return true;
    Alert.alert('', 'الحد 3 مقاطع صوتية');
    return false;
  }

  async function music() {
    if (!room()) return;
    player.pause();
    try {
      const result = await DocumentPicker.getDocumentAsync({ type: 'audio/*', copyToCacheDirectory: true });
      if (result.canceled) return;
      const file = result.assets[0];
      if ((file.size ?? 0) > 10 * 1024 * 1024) return Alert.alert('الملف كبير', 'الحد 10 ميغا');
      const length = await audioLength(file.uri);
      if (!length) return Alert.alert('', 'ما قدرت أقرأ هالملف الصوتي');
      addClip({ url: file.uri, length, start: edit.start, kind: 'music', name: file.name.replace(/\.\w+$/, '').slice(0, 40), mime: file.mimeType ?? 'audio/mpeg' });
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    }
  }

  function voice() {
    if (!room()) return;
    player.pause();
    const from = time >= edit.end - 0.5 ? edit.start : Math.max(time, edit.start);
    seek(from);
    setRecordAt(from);
    setSelected(0);
    setPanel(false);
    setRecording(true);
  }

  function recorded(url: string | null, length: number) {
    setLive(false);
    setRecording(false);
    player.pause();
    seek(recordAt);
    if (url) addClip({ url, length, start: recordAt, kind: 'voice', name: 'تعليق صوتي', mime: 'audio/mp4' });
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

  const share = () => { player.pause(); setSelected(0); setRecording(false); setSharing(true); };

  const leave = () => {
    if (busy || live) return;
    if (recording) return setRecording(false);
    if (writing) return setWriting(null);
    if (picking) return setPicking(false);
    if (sharing) return setSharing(false);
    if (mode === 'edit') { setSelected(0); setPanel(false); return setMode('first'); }
    Alert.alert('تجاهل الفيديو؟', 'رح تخسر التعديلات', [
      { text: 'متابعة التعديل', style: 'cancel' },
      { text: 'تجاهل', style: 'destructive', onPress: closeDraft },
    ]);
  };

  const coverIndex = cover >= 0 ? cover : duration ? Math.min(frames.length - 1, Math.floor((edit.start / duration) * frames.length)) : 0;

  async function send() {
    setBusy(true);
    player.pause();
    try {
      await publishReel(draft, edit, duration, meta, frames[coverIndex] ?? null);
      closeDraft();
      go('reels');
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
      setBusy(false);
    }
  }

  async function keep() {
    setBusy(true);
    try {
      await writeDraft(draft, edit, meta);
      closeDraft();
      Alert.alert('انحفظت المسودة', 'بتلاقيها لما تضغط + بصفحة الريلز');
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
      setBusy(false);
    }
  }

  const openStickers = () => { player.pause(); setPicking(true); };

  const firstTools: Tool[] = [
    { label: 'مقطع\nصوتي', icon: 'music-note-plus', press: music },
    { label: 'نص', icon: 'format-letter-case', press: () => write() },
    { label: 'التعليق\nالصوتي', icon: 'microphone-outline', press: voice },
    { label: 'الشروح\nالتوضيحية', icon: 'closed-caption-outline', press: soon },
    { label: 'ملصقات', icon: 'sticker-emoji', press: openStickers },
    { label: 'تراكب', icon: 'picture-in-picture-bottom-right', press: soon },
  ];
  const editTools: Tool[] = chosenClip
    ? [{ label: 'حذف', icon: 'trash-can-outline', press: () => { commit({ ...edit, audio: edit.audio.filter((c) => c.id !== selected) }); setSelected(0); } }]
    : chosen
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
      { label: 'مقطع صوتي', icon: 'music-note-plus', press: music },
      { label: 'تعليق صوتي', icon: 'microphone-outline', press: voice },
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
              onText={() => write()} onMusic={music} onSoon={soon} />

            {panel && !chosen && !chosenClip && (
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
              {(chosen || chosenClip) && (
                <Pressable style={s.backTool} onPress={() => setSelected(0)} accessibilityLabel="unselect">
                  <Ionicons name="chevron-back" size={28} color="#FFFFFF" />
                </Pressable>
              )}
            </View>
          </>
        )}

        <Soundtrack clips={edit.audio} time={time} playing={playing && !live} speed={edit.speed} />

        {recording && (
          <VoiceRecorder maxSeconds={Math.max(1, (edit.end - recordAt) / edit.speed)}
            onStart={() => { setLive(true); player.currentTime = recordAt; player.play(); }}
            onDone={recorded} onClose={() => setRecording(false)} />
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
          <ShareScreen meta={meta} onChange={setMeta} frames={frames} cover={coverIndex} onCover={setCover} busy={busy}
            onBack={() => { setSharing(false); setMode('first'); player.play(); }} onDraft={keep} onShare={send} />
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
  publishText: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
});
