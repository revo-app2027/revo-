import { LinearGradient } from 'expo-linear-gradient';
import { useEffect, useState } from 'react';
import { Animated, Image, Pressable, StyleSheet, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { img } from './icons';
import { go, useTab } from './tabs-state';

// من اليسار إلى اليمين
const items = [
  ['profile', img.person], ['search', img.search], ['messages', img.chat], ['reels', img.bReels], ['index', img.home],
] as const;

export default function TabBar() {
  const tab = useTab();
  const insets = useSafeAreaInsets();
  const [width, setWidth] = useState(0);
  const active = items.findIndex(([name]) => name === tab);
  const [x] = useState(() => new Animated.Value(active));
  const slot = width / items.length;

  useEffect(() => {
    Animated.spring(x, { toValue: active, useNativeDriver: true, speed: 14, bounciness: 6 }).start();
  }, [active, x]);

  return (
    <View style={[s.wrap, { paddingBottom: insets.bottom + 8 }]}>
      <LinearGradient colors={['#4FA3FF', '#1C73FF', '#4BC3FF']} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={s.border}>
        <View style={s.bar} onLayout={(e) => setWidth(e.nativeEvent.layout.width)}>
          {width > 0 && (
            <Animated.View pointerEvents="none"
              style={[s.spot, { width: slot, transform: [{ translateX: Animated.multiply(x, slot) }] }]}>
              <Image source={{ uri: img.spot }} style={{ width: slot, height: 60 }} resizeMode="stretch" />
              <View style={s.lamp} />
            </Animated.View>
          )}
          {items.map(([name, uri], i) => (
            <Pressable key={name} style={s.item} accessibilityLabel={name} onPress={() => go(name)}>
              <Image source={{ uri }} style={[s.icon, { tintColor: i === active ? '#FFFFFF' : '#A3ADC2' }]} />
            </Pressable>
          ))}
        </View>
      </LinearGradient>
    </View>
  );
}

const s = StyleSheet.create({
  wrap: { backgroundColor: '#050B18', paddingHorizontal: 14, paddingTop: 12 },
  border: { borderRadius: 32, padding: 1.5, boxShadow: '0 0 14px 2px rgba(28, 115, 255, 0.55)' },
  bar: { flexDirection: 'row', direction: 'ltr', height: 62, borderRadius: 31, backgroundColor: '#0D1421', overflow: 'hidden' },
  item: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  icon: { width: 25, height: 25 },
  spot: { position: 'absolute', top: 0, left: 0, alignItems: 'center' },
  lamp: { position: 'absolute', top: 0, width: 34, height: 4, borderBottomLeftRadius: 4, borderBottomRightRadius: 4, backgroundColor: '#4BC3FF', boxShadow: '0 0 10px #4BC3FF' },
});
