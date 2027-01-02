import { ReactNode } from 'react';
import { Image, StyleSheet, View } from 'react-native';
import { img } from './icons';

// نفس الشعار بنص كل الصفحات
export default function Header({ left, right }: { left?: ReactNode; right?: ReactNode }) {
  return (
    <View style={s.bar}>
      <View style={s.side}>{left}</View>
      <Image source={{ uri: img.logo }} style={s.logo} resizeMode="contain" />
      <View style={[s.side, s.end]}>{right}</View>
    </View>
  );
}

const s = StyleSheet.create({
  bar: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', height: 58, paddingHorizontal: 16, borderBottomWidth: 1, borderColor: '#1B2435' },
  side: { flexDirection: 'row', alignItems: 'center', gap: 16, width: 90 },
  end: { justifyContent: 'flex-end' },
  logo: { width: 145, height: 56 },
});
