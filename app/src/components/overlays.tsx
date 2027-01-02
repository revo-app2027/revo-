import { useEffect, useRef, useState } from 'react';
import { PanResponder, StyleSheet, Text, View } from 'react-native';

// نص أو ملصق فوق الفيديو. المكان والحجم نسبة من عرض وطول الفيديو
export type Overlay = { id: number; text: string; x: number; y: number; size: number; color: string; sticker: boolean; start: number; end: number };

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
    <View pointerEvents="box-none" style={[s.row, { width, left: item.x * width - width / 2 + drag.x, top: item.y * height - font * 0.7 + drag.y }]}>
      <View {...(onMove ? pan.panHandlers : {})} pointerEvents={onMove ? 'auto' : 'none'} style={[s.box, selected && s.selected]}>
        <Text style={[s.text, { fontSize: font, lineHeight: font * 1.35, color: item.color }, !item.sticker && s.shadow]}>{item.text}</Text>
      </View>
    </View>
  );
}

export default function Overlays({ items, time, width, height, selected, onMove, onSelect }: Props) {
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
  box: { maxWidth: '92%', paddingHorizontal: 4, borderWidth: 1, borderColor: 'transparent', borderRadius: 8 },
  selected: { borderColor: '#4FA3FF', borderStyle: 'dashed' },
  text: { fontWeight: '800', textAlign: 'center' },
  shadow: { textShadowColor: 'rgba(0,0,0,0.85)', textShadowRadius: 6, textShadowOffset: { width: 0, height: 1 } },
});
