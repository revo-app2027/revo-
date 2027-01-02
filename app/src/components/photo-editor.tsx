import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import { Canvas, createPicture, ImageFormat, Picture, Skia, SkImage } from '@shopify/react-native-skia';
import { ComponentProps, useEffect, useRef, useState } from 'react';
import { ActivityIndicator, Alert, GestureResponderEvent, KeyboardAvoidingView, Modal, PanResponder, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { drawScene, Item, paragraph, place, Scene, Stroke } from './compose';
import { Edited, Shape, useEditRequest } from './edit-store';
import { filters } from './filters';
import PersonAvatar from './person-avatar';

type Mode = '' | 'text' | 'stickers' | 'draw' | 'filters' | 'crop';

const soon = () => Alert.alert('قريباً', 'هذه الميزة قيد العمل');
const colors = ['#FFFFFF', '#000000', '#8B1CFF', '#E04BFF', '#4FA3FF', '#3DDC84', '#FFD23F', '#FF4D5E'];
const stickers = ['😂', '😍', '🥰', '😎', '🤩', '😢', '😡', '🤔', '🔥', '💜', '❤️', '✨', '🎉', '👑', '💯', '👏', '🙏', '🌹', '🌙', '☀️', '🎂', '📍', '⚡', '🎯'];
const clamp = (n: number, low: number, high: number) => Math.min(high, Math.max(low, n));

// تدوير الصورة ربع دورة
function turn(image: SkImage) {
  const w = image.height();
  const h = image.width();
  const surface = Skia.Surface.Make(w, h)!;
  const canvas = surface.getCanvas();
  canvas.translate(w, 0);
  canvas.rotate(90, 0, 0);
  canvas.drawImage(image, 0, 0);
  surface.flush();
  return surface.makeImageSnapshot();
}

// تصغير الصور الكبيرة لحتى يكون التعديل سريع
function load(base64: string) {
  const image = Skia.Image.MakeImageFromEncoded(Skia.Data.fromBase64(base64));
  if (!image) return null;
  const scale = Math.min(1, 1600 / Math.max(image.width(), image.height()));
  if (scale === 1) return image;
  const w = Math.round(image.width() * scale);
  const h = Math.round(image.height() * scale);
  const surface = Skia.Surface.Make(w, h)!;
  surface.getCanvas().drawImageRect(image, Skia.XYWHRect(0, 0, image.width(), image.height()), Skia.XYWHRect(0, 0, w, h), Skia.Paint());
  surface.flush();
  return surface.makeImageSnapshot();
}

function Round({ icon, label, on, onPress, small }: { icon?: ComponentProps<typeof Ionicons>['name']; label: string; on?: boolean; onPress: () => void; small?: boolean }) {
  return (
    <Pressable style={[s.round, small && s.small, on && s.roundOn]} onPress={onPress} accessibilityLabel={label}>
      {label === 'text' ? <Text style={s.aa}>Aa</Text>
        : label === 'stickers' ? <MaterialCommunityIcons name="sticker-emoji" size={25} color="#FFFFFF" />
        : <Ionicons name={icon!} size={small ? 20 : 25} color="#FFFFFF" />}
    </Pressable>
  );
}

function Colors({ value, pick }: { value: string; pick: (color: string) => void }) {
  return (
    <View style={s.colors}>
      {colors.map((color) => (
        <Pressable key={color} accessibilityLabel={`color ${color}`} onPress={() => pick(color)} style={[s.color, { backgroundColor: color }, value === color && s.colorOn]} />
      ))}
    </View>
  );
}

function Editor({ base64, story, avatar, done }: { base64: string; story: boolean; avatar: string; done: (result: Edited | null) => void }) {
  const insets = useSafeAreaInsets();
  const [image, setImage] = useState(() => load(base64));
  const [shape, setShape] = useState<Shape>(story ? 'story' : '1:1');
  const [view, setView] = useState({ zoom: 1, panX: 0, panY: 0 });
  const [filter, setFilter] = useState(0);
  const [strokes, setStrokes] = useState<Stroke[]>([]);
  const [items, setItems] = useState<Item[]>([]);
  const [caption, setCaption] = useState('');
  const [mode, setMode] = useState<Mode>('');
  const [ink, setInk] = useState('#FFFFFF');
  const [draft, setDraft] = useState({ id: 0, text: '', color: '#FFFFFF' });
  const [dragging, setDragging] = useState(false);
  const [stage, setStage] = useState({ width: 280, height: 500 });
  const [busy, setBusy] = useState(false);

  const ratios: Record<Shape, number> = { story: 9 / 16, '9:16': 9 / 16, '1:1': 1, '4:5': 4 / 5, '16:9': 16 / 9, original: image ? clamp(image.width() / image.height(), 0.5, 1.91) : 1 };
  const target = ratios[shape];
  const W = Math.min(stage.width, stage.height * target);
  const H = W / target;
  const scene: Scene | null = image
    ? { image, contain: shape === 'story', ...view, matrix: filters[filter][1], strokes, items, caption: story ? caption : '' }
    : null;
  // الشرح بيبين بخانته وقت التعديل، فما منرسمه مرتين بالمعاينة
  const picture = scene ? createPicture((canvas) => drawScene(canvas, { ...scene, caption: '' }, W, H), { width: W, height: H }) : null;

  // اللمس: رسم، أو تحريك كتابة/ملصق، أو تحريك الصورة، وإصبعين للتكبير
  const live = useRef({ mode, ink, view, items, W, H, scene });
  useEffect(() => { live.current = { mode, ink, view, items, W, H, scene }; });
  const [pan] = useState(() => {
    let grab = { id: 0, x: 0, y: 0, size: 0, zoom: 1, panX: 0, panY: 0, dx: 0, dy: 0, distance: 0, moved: false };
    const spread = (e: GestureResponderEvent) => {
      const [a, b] = e.nativeEvent.touches ?? [];
      return a && b ? Math.hypot(a.pageX - b.pageX, a.pageY - b.pageY) : 0;
    };
    const hit = (x: number, y: number) => [...live.current.items].reverse().find((item) => {
      const { W, H } = live.current;
      const p = paragraph(item.text, item.color, item.size * W, W * 0.9);
      return Math.abs(x - item.x * W) < Math.max(30, p.getLongestLine() / 2) && Math.abs(y - item.y * H) < Math.max(26, p.getHeight() / 2);
    });
    const begin = (e: GestureResponderEvent, id: number, dx: number, dy: number) => {
      const now = live.current;
      const item = now.items.find((i) => i.id === id);
      const at = now.scene ? place(now.scene, now.W, now.H) : { panX: 0, panY: 0 };
      grab = { id, x: item?.x ?? 0, y: item?.y ?? 0, size: item?.size ?? 0, zoom: now.view.zoom, panX: at.panX, panY: at.panY, dx, dy, distance: spread(e), moved: grab.moved };
    };
    const change = (id: number, next: Partial<Item>) => setItems((list) => list.map((i) => (i.id === id ? { ...i, ...next } : i)));
    return PanResponder.create({
      onStartShouldSetPanResponder: () => true,
      onMoveShouldSetPanResponder: () => true,
      onPanResponderTerminationRequest: () => false,
      onPanResponderGrant: (e) => {
        const { locationX: x, locationY: y } = e.nativeEvent;
        const { mode, ink, W, H } = live.current;
        grab.moved = false;
        if (mode === 'draw') {
          grab = { ...grab, x, y };
          setStrokes((list) => [...list, { color: ink, points: [[x / W, y / H]] }]);
          return;
        }
        begin(e, hit(x, y)?.id ?? 0, 0, 0);
      },
      onPanResponderMove: (e, g) => {
        const { mode, W, H } = live.current;
        if (mode === 'draw') {
          const point: [number, number] = [(grab.x + g.dx) / W, (grab.y + g.dy) / H];
          setStrokes((list) => list.map((stroke, i) => (i === list.length - 1 ? { ...stroke, points: [...stroke.points, point] } : stroke)));
          return;
        }
        const distance = spread(e);
        if (!!distance !== !!grab.distance) return begin(e, grab.id, g.dx, g.dy);
        if (Math.hypot(g.dx, g.dy) > 6) grab.moved = true;
        if (distance) {
          grab.moved = true;
          const factor = distance / grab.distance;
          if (grab.id) return change(grab.id, { size: clamp(grab.size * factor, 0.03, 0.5) });
          return setView({ panX: grab.panX, panY: grab.panY, zoom: clamp(grab.zoom * factor, 1, 4) });
        }
        const dx = (g.dx - grab.dx) / W;
        const dy = (g.dy - grab.dy) / H;
        if (grab.id) {
          if (grab.moved) setDragging(true);
          return change(grab.id, { x: clamp(grab.x + dx, 0, 1), y: clamp(grab.y + dy, 0, 1) });
        }
        setView({ zoom: grab.zoom, panX: grab.panX + dx, panY: grab.panY + dy });
      },
      onPanResponderRelease: (_, g) => {
        const { mode, H, items } = live.current;
        setDragging(false);
        const item = items.find((i) => i.id === grab.id);
        if (mode === 'draw' || !item) return;
        // سحبها لتحت = حذف، وكبسة = تعديل
        if (grab.moved && grab.y + (g.dy - grab.dy) / H > 0.9) setItems((list) => list.filter((i) => i.id !== item.id));
        else if (!grab.moved) {
          setDraft({ id: item.id, text: item.text, color: item.color });
          setMode('text');
        }
      },
    });
  });

  const toggle = (next: Mode) => setMode((now) => (now === next ? '' : next));
  const reset = () => setView({ zoom: 1, panX: 0, panY: 0 });
  const add = (text: string, color: string, size: number) =>
    setItems((list) => [...list, { id: Date.now(), text, color, size, x: 0.5, y: 0.45 }]);

  function write() {
    setDraft({ id: 0, text: '', color: '#FFFFFF' });
    setMode('text');
  }

  function finishText() {
    const text = draft.text.trim();
    if (draft.id) setItems((list) => (text ? list.map((i) => (i.id === draft.id ? { ...i, text, color: draft.color } : i)) : list.filter((i) => i.id !== draft.id)));
    else if (text) add(text, draft.color, 0.09);
    setMode('');
  }

  function save() {
    if (!scene || busy) return;
    setBusy(true);
    // مهلة صغيرة حتى يبين مؤشر الانتظار
    setTimeout(() => {
      try {
        const natural = W / place(scene, W, H).scale;
        const width = story ? 1080 : Math.round(clamp(natural, 320, 1080));
        const height = Math.round(width / target);
        const surface = Skia.Surface.Make(width, height)!;
        drawScene(surface.getCanvas(), scene, width, height);
        surface.flush();
        done({ base64: surface.makeImageSnapshot().encodeToBase64(ImageFormat.JPEG, 82), width, height });
      } catch (e: any) {
        setBusy(false);
        Alert.alert('خطأ', e.message);
      }
    }, 50);
  }

  const thumb = image ? 66 / Math.min(image.width(), image.height()) : 0;

  return (
    <KeyboardAvoidingView behavior="padding" style={[s.screen, { paddingTop: insets.top + 8, paddingBottom: insets.bottom + 8 }]}>
      <View style={[s.card, { marginHorizontal: story ? 44 : 14 }]}>
        <View style={s.stage} onLayout={(e) => setStage(e.nativeEvent.layout)}>
          {picture ? (
            <View style={{ width: W, height: H, borderRadius: 18, overflow: 'hidden' }} {...pan.panHandlers} testID="frame">
              <View pointerEvents="none">
                <Canvas style={{ width: W, height: H }}>
                  <Picture picture={picture} />
                </Canvas>
                {dragging && (
                  <View style={s.trash}><Ionicons name="trash-outline" size={26} color="#FFFFFF" /></View>
                )}
              </View>
            </View>
          ) : <Text style={s.muted}>ما قدرت افتح هالصورة، جرب غيرها</Text>}
        </View>
        {story && mode === '' && (
          <TextInput style={s.caption} placeholder="إضافة شرح توضيحي... ✍️" placeholderTextColor="#A6BCE8" value={caption} onChangeText={setCaption} maxLength={150} multiline />
        )}
      </View>

      <View style={[s.close, { top: insets.top + 30 }]}>
        <Round icon="close" label="cancel edit" onPress={() => done(null)} />
      </View>
      {story && (
        <Pressable style={[s.music, { top: insets.top + 16 }]} onPress={soon}>
          <Ionicons name="volume-medium" size={18} color="#FFFFFF" />
          <Text style={s.white}>إضافة موسيقى ✨</Text>
        </Pressable>
      )}
      <View style={[s.side, { top: insets.top + 30 }]}>
        <Round label="text" on={mode === 'text'} onPress={write} />
        <Round label="stickers" on={mode === 'stickers'} onPress={() => toggle('stickers')} />
        <Round icon="musical-notes-outline" label="music" onPress={soon} />
        <Round icon="brush-outline" label="draw" on={mode === 'draw'} onPress={() => toggle('draw')} />
        <Round icon="sparkles" label="filters" on={mode === 'filters'} onPress={() => toggle('filters')} />
        <Round icon="download-outline" label="download" onPress={soon} />
        <Round icon="link" label="link" onPress={soon} />
        <Round icon={mode === 'crop' ? 'chevron-up' : 'chevron-down'} label="crop" small on={mode === 'crop'} onPress={() => toggle('crop')} />
      </View>

      {mode === 'text' && (
        <View style={s.typing}>
          <TextInput style={[s.big, { color: draft.color }]} autoFocus multiline maxLength={120} value={draft.text}
            onChangeText={(text) => setDraft({ ...draft, text })} placeholder="اكتب..." placeholderTextColor="#A3ADC2" />
          <Colors value={draft.color} pick={(color) => setDraft({ ...draft, color })} />
          <Pressable style={s.done} onPress={finishText}><Text style={s.white}>تم</Text></Pressable>
        </View>
      )}

      <View style={s.bottom}>
        {mode === 'stickers' && (
          <ScrollView style={{ maxHeight: 170 }} contentContainerStyle={s.stickers}>
            {stickers.map((sticker) => (
              <Pressable key={sticker} onPress={() => { add(sticker, '#FFFFFF', 0.18); setMode(''); }}>
                <Text style={s.sticker}>{sticker}</Text>
              </Pressable>
            ))}
          </ScrollView>
        )}
        {mode === 'draw' && (
          <View style={s.panel}>
            <Colors value={ink} pick={setInk} />
            <View style={s.line}>
              <Round icon="arrow-undo" label="undo" small onPress={() => setStrokes((list) => list.slice(0, -1))} />
              <Pressable style={s.done} onPress={() => setMode('')}><Text style={s.white}>تم</Text></Pressable>
            </View>
          </View>
        )}
        {mode === 'filters' && image && (
          <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={s.filters}>
            {filters.map(([name, matrix], i) => (
              <Pressable key={name} style={s.filter} onPress={() => setFilter(i)}>
                <View style={[s.thumb, filter === i && s.thumbOn]} pointerEvents="none">
                  <Canvas style={{ width: 66, height: 66 }}>
                    <Picture picture={createPicture((canvas) => drawScene(canvas, { image, contain: false, zoom: 1, panX: 0, panY: 0, matrix, strokes: [], items: [], caption: '' }, 66, 66))} />
                  </Canvas>
                </View>
                <Text style={[s.muted, filter === i && s.white]}>{name}</Text>
              </Pressable>
            ))}
          </ScrollView>
        )}
        {mode === 'crop' && (
          <View style={s.panel}>
            <View style={s.line}>
              {((story ? [['story', 'كاملة'], ['9:16', '9:16'], ['4:5', '4:5'], ['1:1', 'مربع']] : [['original', 'أصلي'], ['1:1', 'مربع'], ['4:5', '4:5'], ['16:9', '16:9'], ['9:16', '9:16']]) as [Shape, string][]).map(([key, label]) => (
                <Pressable key={key} style={[s.chip, shape === key && s.chipOn]} onPress={() => { setShape(key); reset(); }}>
                  <Text style={[s.muted, shape === key && s.white]}>{label}</Text>
                </Pressable>
              ))}
            </View>
            <View style={s.line}>
              <Round icon="refresh" label="rotate" small onPress={() => { if (image) { setImage(turn(image)); reset(); } }} />
              <Round icon="remove" label="zoom out" small onPress={() => setView({ ...view, zoom: clamp(view.zoom / 1.25, 1, 4) })} />
              <Round icon="add" label="zoom in" small onPress={() => setView({ ...view, zoom: clamp(view.zoom * 1.25, 1, 4) })} />
            </View>
          </View>
        )}
        {mode === '' && (story ? (
          <View style={s.publish}>
            <Pressable style={s.send} onPress={save} disabled={busy} accessibilityLabel="publish">
              {busy ? <ActivityIndicator color="#FFFFFF" /> : <Ionicons name="send" size={26} color="#FFFFFF" />}
            </Pressable>
            <Pressable style={s.pill} onPress={soon}>
              <View style={s.star}><Ionicons name="star" size={16} color="#FFFFFF" /></View>
              <Text style={s.pillText} numberOfLines={1}>الأصدقاء...</Text>
            </Pressable>
            <Pressable style={s.pill} onPress={save} disabled={busy}>
              <PersonAvatar url={avatar} size={30} />
              <Text style={s.pillText}>قصتك</Text>
            </Pressable>
          </View>
        ) : (
          <Pressable style={s.next} onPress={save} disabled={busy}>
            {busy ? <ActivityIndicator color="#FFFFFF" /> : <Text style={s.pillText}>التالي</Text>}
          </Pressable>
        ))}
      </View>
    </KeyboardAvoidingView>
  );
}

export default function PhotoEditor() {
  const request = useEditRequest();
  return (
    <Modal visible={!!request} animationType="slide" onRequestClose={() => request?.done(null)}>
      {request && <Editor base64={request.base64} story={request.story} avatar={request.avatar} done={request.done} />}
    </Modal>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#090D16' },
  card: { flex: 1, borderRadius: 18, backgroundColor: '#0E1422', overflow: 'hidden' },
  stage: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  caption: { color: '#FFFFFF', textAlign: 'right', paddingHorizontal: 16, paddingVertical: 12, fontSize: 15, maxHeight: 80 },
  close: { position: 'absolute', left: 14 },
  music: { position: 'absolute', alignSelf: 'center', flexDirection: 'row', alignItems: 'center', gap: 6, paddingHorizontal: 14, height: 34, borderRadius: 17, borderWidth: 1, borderColor: '#334260', backgroundColor: 'rgba(20, 28, 43, 0.85)' },
  side: { position: 'absolute', right: 8, gap: 10, alignItems: 'center' },
  round: { width: 44, height: 44, borderRadius: 22, borderWidth: 1, borderColor: '#334260', backgroundColor: 'rgba(20, 28, 43, 0.85)', alignItems: 'center', justifyContent: 'center' },
  small: { width: 38, height: 38, borderRadius: 19 },
  roundOn: { backgroundColor: '#1C73FF', borderColor: '#6BA4FF' },
  aa: { color: '#FFFFFF', fontSize: 19, fontWeight: '700' },
  trash: { position: 'absolute', bottom: 8, alignSelf: 'center', width: 48, height: 48, borderRadius: 24, backgroundColor: 'rgba(255, 77, 94, 0.9)', alignItems: 'center', justifyContent: 'center' },
  typing: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, backgroundColor: 'rgba(5, 11, 24, 0.88)', justifyContent: 'center', alignItems: 'center', gap: 20, padding: 20 },
  big: { alignSelf: 'stretch', fontSize: 32, textAlign: 'center', fontWeight: '700' },
  colors: { flexDirection: 'row', justifyContent: 'center', gap: 10 },
  color: { width: 28, height: 28, borderRadius: 14, borderWidth: 1.5, borderColor: '#546380' },
  colorOn: { borderWidth: 3, borderColor: '#6BA4FF', transform: [{ scale: 1.2 }] },
  done: { height: 38, paddingHorizontal: 26, borderRadius: 19, backgroundColor: '#1C73FF', alignItems: 'center', justifyContent: 'center' },
  bottom: { paddingTop: 10, minHeight: 66, justifyContent: 'center' },
  panel: { gap: 12, paddingHorizontal: 10 },
  line: { flexDirection: 'row-reverse', justifyContent: 'center', alignItems: 'center', gap: 10 },
  stickers: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'center', gap: 12, paddingHorizontal: 12 },
  sticker: { fontSize: 34 },
  filters: { paddingHorizontal: 12, gap: 10 },
  filter: { alignItems: 'center', gap: 4 },
  thumb: { borderRadius: 10, borderWidth: 2, borderColor: 'transparent', overflow: 'hidden' },
  thumbOn: { borderColor: '#6BA4FF' },
  chip: { minWidth: 56, height: 34, borderRadius: 17, borderWidth: 1, borderColor: '#29354C', alignItems: 'center', justifyContent: 'center', paddingHorizontal: 10 },
  chipOn: { backgroundColor: '#1C73FF', borderColor: '#6BA4FF' },
  muted: { color: '#A3ADC2', fontSize: 12 },
  white: { color: '#FFFFFF', fontSize: 13, fontWeight: '700' },
  publish: { flexDirection: 'row', alignItems: 'center', gap: 8, paddingHorizontal: 12 },
  send: { width: 52, height: 52, borderRadius: 26, backgroundColor: '#4B87FF', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 12px #1C73FF' },
  pill: { flex: 1, flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'center', gap: 8, height: 52, borderRadius: 26, borderWidth: 1, borderColor: '#2D3951', backgroundColor: '#141C2B' },
  pillText: { color: '#FFFFFF', fontSize: 15, fontWeight: '700' },
  star: { width: 26, height: 26, borderRadius: 13, backgroundColor: '#22C55E', alignItems: 'center', justifyContent: 'center' },
  next: { marginHorizontal: 14, height: 50, borderRadius: 25, backgroundColor: '#1C73FF', alignItems: 'center', justifyContent: 'center' },
});
