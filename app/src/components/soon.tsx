import { StyleSheet, Text } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';

export default function Soon({ title }: { title: string }) {
  return (
    <SafeAreaView style={s.screen} edges={['top', 'left', 'right']}>
      <Text style={s.title}>{title}</Text>
      <Text style={s.text}>قريباً</Text>
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A', alignItems: 'center', justifyContent: 'center', gap: 8 },
  title: { color: '#FFFFFF', fontSize: 22, fontWeight: '800' },
  text: { color: '#A7A3C2', fontSize: 15 },
});
