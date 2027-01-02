import { Ionicons } from '@expo/vector-icons';
import { Image } from 'expo-image';
import { VideoThumbnail } from 'expo-video';
import { useEffect, useRef, useState } from 'react';
import { PanResponder, Pressable, StyleSheet, Text, View } from 'react-native';
import { Overlay } from './overlays';
import { Edit } from './reels-store';
import { Clip } from './soundtrack';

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
function Bar({ item, left, selected, duration, fixed, onSelect, onHold, onChange }: {
  item: Pick<Overlay, 'id' | 'text' | 'start' | 'end'>; fixed?: boolean; left: number; selected: boolean; duration: number;
  onSelect: () => void; onHold: () => void; onChange: (start: number, end: number, done: boolean) => void;
}) {
  const first = useRef({ start: item.start, end: item.end });
  const grab = () => { first.current = { start: item.start, end: item.end }; onHold(); };
  const values = (side: 'start' | 'end' | 'all', by: number): [number, number] => {
    const { start, end } = first.current;
    if (side === 'start') return [clamp(start + by, 0, end - 0.5), end];
    if (side === 'end') return [start, clamp(end + by, start + 0.5, duration)];
    // الصوت طوله ثابت وبس بينتقل
    const shift = clamp(by, -start, fixed ? duration - 0.5 - start : duration - end);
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
      <View {...body} style={[s.bar, fixed && s.sound, { left, width }, selected && s.barOn]} accessibilityLabel={'bar ' + item.text}>
        <Text style={s.barText} numberOfLines={1}>{item.text}</Text>
      </View>
      {selected && !fixed && (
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
  onMusic: () => void;
  onSoon: () => void;
};

export default function Timeline({ edit: saved, duration, time, selected, frames, onPause, onSeek, onCommit, onSelect, onText, onMusic, onSoon }: Props) {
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

  const clipEnd = (clip: Clip) => clip.start + clip.length * saved.speed;
  const moveClip = (id: number) => (start: number, _end: number, done: boolean) => {
    const next = { ...saved, audio: saved.audio.map((c) => (c.id === id ? { ...c, start } : c)) };
    if (!done) return setHeld((h) => h && { ...h, edit: next });
    setHeld(null);
    if (saved.audio.find((c) => c.id === id)?.start !== start) { onCommit(next); onSelect(id); }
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
      {saved.audio.length === 0 && (
        <Pressable style={s.lane} onPress={onMusic}>
          <Text style={s.laneText}>+   إضافة مقطع صوتي  ♫</Text>
        </Pressable>
      )}
      {saved.audio.map((original) => {
        const clip = edit.audio.find((c) => c.id === original.id) ?? original;
        const item = { id: clip.id, text: (clip.kind === 'voice' ? '🎙 ' : '♫ ') + clip.name, start: clip.start, end: clipEnd(clip) };
        return (
          <View key={clip.id} style={s.lane}>
            <Bar item={item} fixed left={x + clip.start * PPS} selected={clip.id === selected} duration={duration}
              onSelect={() => onSelect(clip.id)} onHold={hold} onChange={moveClip(clip.id)} />
          </View>
        );
      })}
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
  sound: { backgroundColor: '#0E7C86' },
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
