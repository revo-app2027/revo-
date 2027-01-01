import { MaterialCommunityIcons } from '@expo/vector-icons';
import * as ImagePicker from 'expo-image-picker';
import { LinearGradient } from 'expo-linear-gradient';
import { useEffect, useState } from 'react';
import { Alert, Image, Pressable, StyleSheet, View } from 'react-native';
import { supabase } from '../lib/supabase';

export default function Avatar() {
  const [url, setUrl] = useState('');

  useEffect(() => {
    (async () => {
      const { data: auth } = await supabase.auth.getUser();
      if (!auth.user) return;
      const { data } = await supabase.from('profiles').select('avatar_url').eq('id', auth.user.id).maybeSingle();
      setUrl(data?.avatar_url ?? '');
    })();
  }, []);

  async function pick() {
    const result = await ImagePicker.launchImageLibraryAsync({ mediaTypes: ['images'], allowsEditing: true, aspect: [1, 1], quality: 0.5, base64: true });
    if (result.canceled) return;
    try {
      const image = result.assets[0];
      const { data: auth } = await supabase.auth.getUser();
      const id = auth.user!.id;
      const path = `${id}/${Date.now()}.jpg`;
      const file = Uint8Array.from(atob(image.base64!), (c) => c.charCodeAt(0));
      const bucket = supabase.storage.from('avatars');
      const up = await bucket.upload(path, file, { contentType: image.mimeType ?? 'image/jpeg' });
      if (up.error) throw up.error;
      const link = bucket.getPublicUrl(path).data.publicUrl;
      const { error } = await supabase.from('profiles').upsert({ id, avatar_url: link });
      if (error) throw error;
      setUrl(link);
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    }
  }

  return (
    <Pressable onPress={pick}>
      <LinearGradient colors={['#4FA3FF', '#8B1CFF', '#E04BFF']} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={s.ring}>
        <View style={s.inner}>
          {url
            ? <Image source={{ uri: url }} style={s.image} onError={() => Alert.alert('خطأ', 'تعذر تحميل الصورة')} />
            : <MaterialCommunityIcons name="crown" size={44} color="#F5B942" />}
        </View>
      </LinearGradient>
    </Pressable>
  );
}

const s = StyleSheet.create({
  ring: { width: 96, height: 96, borderRadius: 48, padding: 3 },
  inner: { flex: 1, borderRadius: 45, backgroundColor: '#0D0A24', alignItems: 'center', justifyContent: 'center', overflow: 'hidden' },
  image: { width: 84, height: 84, borderRadius: 42 },
});
