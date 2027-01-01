import { Ionicons } from '@expo/vector-icons';
import { Image, View } from 'react-native';

export default function PersonAvatar({ url, size }: { url?: string | null; size: number }) {
  const round = { width: size, height: size, borderRadius: size / 2, borderWidth: 1.5, borderColor: '#8B1CFF' };
  return url
    ? <Image source={{ uri: url }} style={round} />
    : (
      <View style={[round, { alignItems: 'center', justifyContent: 'center', backgroundColor: '#15112E' }]}>
        <Ionicons name="person" size={size / 2} color="#A7A3C2" />
      </View>
    );
}
