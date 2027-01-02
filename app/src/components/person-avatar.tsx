import { Ionicons } from '@expo/vector-icons';
import { Image, View } from 'react-native';

export default function PersonAvatar({ url, size }: { url?: string | null; size: number }) {
  const round = { width: size, height: size, borderRadius: size / 2, borderWidth: 1.5, borderColor: '#1C73FF' };
  return url
    ? <Image source={{ uri: url }} style={round} />
    : (
      <View style={[round, { alignItems: 'center', justifyContent: 'center', backgroundColor: '#141C2B' }]}>
        <Ionicons name="person" size={size / 2} color="#A3ADC2" />
      </View>
    );
}
