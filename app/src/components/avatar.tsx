import { Ionicons, MaterialCommunityIcons } from '@expo/vector-icons';
import * as ImagePicker from 'expo-image-picker';
import { LinearGradient } from 'expo-linear-gradient';
import { useEffect, useState } from 'react';
import { Alert, Image, Modal, Pressable, StyleSheet, Text, View } from 'react-native';
import { supabase } from '../lib/supabase';

export default function Avatar() {
  const [url, setUrl] = useState('');
  const [open, setOpen] = useState(false);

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

  async function remove() {
    try {
      const { data: auth } = await supabase.auth.getUser();
      const id = auth.user!.id;
      const { error } = await supabase.from('profiles').update({ avatar_url: null }).eq('id', id);
      if (error) throw error;
      // حذف الملف نفسه من التخزين
      const path = url.split('/avatars/')[1];
      if (path) await supabase.storage.from('avatars').remove([path]);
      setUrl('');
      setOpen(false);
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    }
  }

  const confirmRemove = () => Alert.alert('حذف الصورة', 'متأكد بدك تحذف صورتك؟', [
    { text: 'إلغاء', style: 'cancel' },
    { text: 'حذف', style: 'destructive', onPress: remove },
  ]);

  return (
    <>
    <Modal visible={open} transparent animationType="fade" onRequestClose={() => setOpen(false)}>
      <View style={s.viewer}>
        <Pressable style={s.close} onPress={() => setOpen(false)} hitSlop={12} accessibilityLabel="close">
          <Ionicons name="close" size={30} color="#FFFFFF" />
        </Pressable>
        {url
          ? <Image source={{ uri: url }} style={s.big} resizeMode="cover" />
          : <MaterialCommunityIcons name="crown" size={120} color="#F5B942" />}
        <View style={s.actions}>
          <Pressable style={s.change} onPress={pick}>
            <Ionicons name="images-outline" size={20} color="#FFFFFF" />
            <Text style={s.actionText}>{url ? 'تبديل الصورة' : 'إضافة صورة'}</Text>
          </Pressable>
          {url !== '' && (
            <Pressable style={s.delete} onPress={confirmRemove}>
              <Ionicons name="trash-outline" size={20} color="#FF6B81" />
              <Text style={[s.actionText, { color: '#FF6B81' }]}>حذف الصورة</Text>
            </Pressable>
          )}
        </View>
      </View>
    </Modal>
    <Pressable onPress={() => setOpen(true)} accessibilityLabel="avatar">
      <LinearGradient colors={['#4FA3FF', '#1C73FF', '#4BC3FF']} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={s.ring}>
        <View style={s.inner}>
          {url
            ? <Image source={{ uri: url }} style={s.image} onError={() => Alert.alert('خطأ', 'تعذر تحميل الصورة')} />
            : <MaterialCommunityIcons name="crown" size={44} color="#F5B942" />}
        </View>
      </LinearGradient>
    </Pressable>
    </>
  );
}

const s = StyleSheet.create({
  ring: { width: 96, height: 96, borderRadius: 48, padding: 3 },
  inner: { flex: 1, borderRadius: 45, backgroundColor: '#0D1421', alignItems: 'center', justifyContent: 'center', overflow: 'hidden' },
  image: { width: 84, height: 84, borderRadius: 42 },
  viewer: { flex: 1, backgroundColor: 'rgba(5, 11, 24, 0.97)', alignItems: 'center', justifyContent: 'center', padding: 24 },
  close: { position: 'absolute', top: 48, left: 20 },
  big: { width: '100%', aspectRatio: 1, borderRadius: 20, borderWidth: 2, borderColor: '#1C73FF' },
  actions: { alignSelf: 'stretch', gap: 12, marginTop: 28 },
  change: { flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'center', gap: 8, height: 50, borderRadius: 14, backgroundColor: '#1C73FF' },
  delete: { flexDirection: 'row-reverse', alignItems: 'center', justifyContent: 'center', gap: 8, height: 50, borderRadius: 14, borderWidth: 1.5, borderColor: '#FF6B81' },
  actionText: { color: '#FFFFFF', fontSize: 15, fontWeight: '600' },
});
