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
