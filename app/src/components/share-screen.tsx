import { Ionicons } from '@expo/vector-icons';
import { Image } from 'expo-image';
import { VideoThumbnail } from 'expo-video';
import { useState } from 'react';
import { ActivityIndicator, KeyboardAvoidingView, Pressable, ScrollView, StyleSheet, Switch, Text, TextInput, View } from 'react-native';
import { supabase } from '../lib/supabase';
import { Meta } from './reels-store';

type Person = { id: string; username: string | null };
type Props = {
  meta: Meta;
  frames: VideoThumbnail[];
  cover: number;
  busy: boolean;
  onChange: (meta: Meta) => void;
  onCover: (index: number) => void;
  onBack: () => void;
  onDraft: () => void;
  onShare: () => void;
};

const audiences = [['public', 'الكل', 'earth'], ['followers', 'المتابعين', 'people'], ['private', 'أنا بس', 'lock-closed']] as const;

export default function ShareScreen({ meta, frames, cover, busy, onChange, onCover, onBack, onDraft, onShare }: Props) {
  const [covers, setCovers] = useState(false);
  const [tagging, setTagging] = useState(false);
  const [query, setQuery] = useState('');
  const [found, setFound] = useState<Person[]>([]);
  const change = (values: Partial<Meta>) => onChange({ ...meta, ...values });

  async function search(text: string) {
    setQuery(text);
    const clean = text.trim().replace(/[%_\\,]/g, '');
    if (!clean) return setFound([]);
    const { data } = await supabase.from('profiles').select('id, username').ilike('username', `%${clean}%`).limit(6);
    setFound((data ?? []) as Person[]);
  }

  function tag(person: Person) {
    if (meta.tags.length < 10 && !meta.tags.some((t) => t.id === person.id)) {
      change({ tags: [...meta.tags, { id: person.id, name: person.username ?? 'مستخدم' }] });
    }
    setQuery('');
    setFound([]);
  }

  return (
    <KeyboardAvoidingView behavior="padding" style={s.screen}>
      <View style={s.top}>
        <Pressable onPress={onBack} disabled={busy} hitSlop={12} accessibilityLabel="share back">
          <Ionicons name="arrow-forward" size={26} color="#FFFFFF" />
        </Pressable>
        <Text style={s.title}>مقطع ريلز جديد</Text>
      </View>

      <ScrollView contentContainerStyle={s.content} keyboardShouldPersistTaps="handled" pointerEvents={busy ? 'none' : 'auto'}>
        <View style={s.cover}>
          {frames[cover] && <Image source={frames[cover]} style={StyleSheet.absoluteFill} contentFit="cover" />}
          <Pressable style={[s.pill, { top: 10 }]} onPress={onBack}><Text style={s.pillText}>معاينة</Text></Pressable>
          <Pressable style={[s.pill, { bottom: 10 }]} onPress={() => setCovers(!covers)}><Text style={s.pillText}>تعديل الغلاف</Text></Pressable>
        </View>
        {covers && (
          <ScrollView horizontal contentContainerStyle={s.strip} showsHorizontalScrollIndicator={false}>
            {frames.length === 0 && <Text style={s.hint}>ما في لقطات للاختيار</Text>}
            {frames.map((frame, i) => (
              <Pressable key={i} onPress={() => onCover(i)} style={[s.frame, cover === i && s.frameOn]} accessibilityLabel={'cover ' + i}>
                <Image source={frame} style={s.fill} contentFit="cover" />
              </Pressable>
            ))}
          </ScrollView>
        )}

        <TextInput style={s.caption} placeholder="اكتب شرحاً توضيحياً وأضف هاشتاغ..." placeholderTextColor="#7C879F"
          multiline maxLength={500} value={meta.caption} onChangeText={(caption) => change({ caption })} />
        <Pressable style={s.chip} onPress={() => change({ caption: `${meta.caption}${meta.caption && !meta.caption.endsWith(' ') ? ' ' : ''}#` })}>
          <Text style={s.chipText}>#  علامات الهاشتاغ</Text>
        </Pressable>

        <Pressable style={s.line} onPress={() => setTagging(!tagging)}>
          <Ionicons name="person-add-outline" size={22} color="#FFFFFF" />
          <Text style={s.label}>إشارة إلى الأشخاص</Text>
        </Pressable>
        {meta.tags.length > 0 && (
          <View style={s.tags}>
            {meta.tags.map((t) => (
              <Pressable key={t.id} style={s.chip} onPress={() => change({ tags: meta.tags.filter((o) => o.id !== t.id) })}>
                <Text style={s.chipText}>@{t.name}  ✕</Text>
              </Pressable>
            ))}
          </View>
        )}
        {tagging && (
          <View style={s.search}>
            <TextInput style={s.input} placeholder="ابحث باسم المستخدم" placeholderTextColor="#7C879F" autoCapitalize="none" value={query} onChangeText={search} />
            {found.map((person) => (
              <Pressable key={person.id} style={s.person} onPress={() => tag(person)}>
                <Text style={s.label}>@{person.username}</Text>
              </Pressable>
            ))}
          </View>
        )}

        <View style={s.line}>
          <Ionicons name="location-outline" size={22} color="#FFFFFF" />
          <TextInput style={s.inline} placeholder="إضافة موقع (اكتبه)" placeholderTextColor="#7C879F" maxLength={80}
            value={meta.location} onChangeText={(location) => change({ location })} />
        </View>
        <View style={s.line}>
          <Ionicons name="musical-notes-outline" size={22} color="#FFFFFF" />
          <TextInput style={s.inline} placeholder="تسمية المقطع الصوتي (الصوت الأصلي)" placeholderTextColor="#7C879F" maxLength={80}
            value={meta.audioTitle} onChangeText={(audioTitle) => change({ audioTitle })} />
        </View>

        <View style={s.line}>
          <Ionicons name="eye-outline" size={22} color="#FFFFFF" />
          <Text style={s.label}>الجمهور</Text>
        </View>
        <View style={s.tags}>
          {audiences.map(([value, label, icon]) => (
            <Pressable key={value} style={[s.chip, s.choice, meta.audience === value && s.chipOn]} onPress={() => change({ audience: value })}>
              <Ionicons name={icon} size={15} color="#FFFFFF" />
              <Text style={s.chipText}>{label}</Text>
            </Pressable>
          ))}
        </View>

        <View style={s.line}>
          <Ionicons name="sparkles-outline" size={22} color="#FFFFFF" />
          <Text style={s.label}>إضافة علامة AI</Text>
          <Switch value={meta.ai} onValueChange={(ai) => change({ ai })} trackColor={{ true: '#1C73FF', false: '#2B3B5C' }} thumbColor="#FFFFFF" />
        </View>
        {meta.audience === 'public' && (
          <View style={s.line}>
            <Ionicons name="add-circle-outline" size={22} color="#FFFFFF" />
            <Text style={s.label}>إضافة الغلاف إلى قصتك</Text>
            <Switch value={meta.story} onValueChange={(story) => change({ story })} trackColor={{ true: '#1C73FF', false: '#2B3B5C' }} thumbColor="#FFFFFF" />
          </View>
        )}
      </ScrollView>

      <View style={s.bottom}>
        <Pressable style={[s.button, s.secondary]} onPress={onDraft} disabled={busy}>
          <Text style={s.buttonText}>حفظ كمسودة</Text>
        </Pressable>
        <Pressable style={s.button} onPress={onShare} disabled={busy}>
          {busy ? <ActivityIndicator color="#FFFFFF" /> : <Text style={s.buttonText}>مشاركة</Text>}
        </Pressable>
      </View>
    </KeyboardAvoidingView>
  );
}

const s = StyleSheet.create({
  screen: { position: 'absolute', top: 0, bottom: 0, left: 0, right: 0, backgroundColor: '#050B18', direction: 'ltr' },
  top: { flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 18, paddingVertical: 12 },
  title: { color: '#FFFFFF', fontSize: 19, fontWeight: '800' },
  content: { padding: 16, gap: 14 },
  cover: { alignSelf: 'center', width: 150, height: 262, borderRadius: 18, overflow: 'hidden', backgroundColor: '#000000', borderWidth: 1.5, borderColor: '#1C73FF' },
  fill: { width: '100%', height: '100%' },
  pill: { position: 'absolute', alignSelf: 'center', backgroundColor: 'rgba(16,26,46,0.9)', borderRadius: 12, paddingHorizontal: 14, paddingVertical: 7 },
  pillText: { color: '#FFFFFF', fontSize: 12.5, fontWeight: '700' },
  strip: { gap: 8, flexGrow: 1, justifyContent: 'center' },
  frame: { width: 44, height: 72, borderRadius: 8, overflow: 'hidden', borderWidth: 2, borderColor: 'transparent', backgroundColor: '#17233C' },
  frameOn: { borderColor: '#4FA3FF' },
  caption: { minHeight: 70, color: '#FFFFFF', fontSize: 15, textAlign: 'right', textAlignVertical: 'top', borderBottomWidth: 1, borderColor: '#1B2435' },
  chip: { alignSelf: 'flex-end', backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C', borderRadius: 12, paddingHorizontal: 14, paddingVertical: 9 },
  chipOn: { backgroundColor: '#1C73FF', borderColor: '#4FA3FF' },
  chipText: { color: '#FFFFFF', fontSize: 13, fontWeight: '700' },
  choice: { flexDirection: 'row-reverse', alignItems: 'center', gap: 6 },
  line: { flexDirection: 'row-reverse', alignItems: 'center', gap: 12, minHeight: 44 },
  label: { flex: 1, color: '#FFFFFF', fontSize: 15, textAlign: 'right' },
  inline: { flex: 1, color: '#FFFFFF', fontSize: 14.5, textAlign: 'right', padding: 0 },
  tags: { flexDirection: 'row-reverse', flexWrap: 'wrap', gap: 8 },
  search: { gap: 4 },
  input: { backgroundColor: '#0D1421', color: '#FFFFFF', borderRadius: 12, borderWidth: 1, borderColor: '#2B3B5C', padding: 12, textAlign: 'right' },
  person: { flexDirection: 'row-reverse', paddingVertical: 10, paddingHorizontal: 8 },
  hint: { color: '#A3ADC2', fontSize: 12.5 },
  bottom: { flexDirection: 'row', gap: 10, padding: 14, borderTopWidth: 1, borderColor: '#1B2435' },
  button: { flex: 1, height: 50, borderRadius: 14, backgroundColor: '#1C73FF', alignItems: 'center', justifyContent: 'center' },
  secondary: { backgroundColor: '#101A2E', borderWidth: 1, borderColor: '#2B3B5C' },
  buttonText: { color: '#FFFFFF', fontSize: 15, fontWeight: '800' },
});
