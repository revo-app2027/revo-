import { StyleSheet, Text, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Header from './header';

export default function Soon({ title }: { title: string }) {
  return (
    <SafeAreaView style={s.screen} edges={['top', 'left', 'right']}>
      <Header />
      <View style={s.body}>
        <Text style={s.title}>{title}</Text>
        <Text style={s.text}>قريباً</Text>
      </View>
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#050B18' },
  body: { flex: 1, alignItems: 'center', justifyContent: 'center', gap: 8 },
  title: { color: '#FFFFFF', fontSize: 22, fontWeight: '800' },
  text: { color: '#A3ADC2', fontSize: 15 },
});
