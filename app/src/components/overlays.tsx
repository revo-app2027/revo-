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
