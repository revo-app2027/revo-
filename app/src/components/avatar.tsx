import * as ImagePicker from 'expo-image-picker';
import { useEffect, useState } from 'react';
import { Alert, Image, Pressable, Text } from 'react-native';
import { supabase } from '../lib/supabase';

export default function Avatar() {
  const [url, setUrl] = useState('');

  useEffect(() => {
    (async () => {
      const { data: auth } = await supabase.auth.getUser();
      const { data } = await supabase.from('profiles').select('avatar_url').eq('id', auth.user?.id).maybeSingle();
      setUrl(data?.avatar_url ?? '');
    })();
  }, []);

  async function pick() {
    const result = await ImagePicker.launchImageLibraryAsync({ mediaTypes: ['images'], allowsEditing: true, aspect: [1, 1], quality: 0.5 });
    if (result.canceled) return;
    try {
      const image = result.assets[0];
      const { data: auth } = await supabase.auth.getUser();
      const id = auth.user!.id;
      const path = `${id}/${Date.now()}.jpg`;
      const file = await fetch(image.uri).then((r) => r.arrayBuffer());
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
      {url
        ? <Image source={{ uri: url }} style={{ width: 88, height: 88, borderRadius: 44, borderWidth: 3, borderColor: '#8B1CFF' }} />
        : <Text style={{ fontSize: 48 }}>👑</Text>}
    </Pressable>
  );
}
