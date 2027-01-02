import { Ionicons } from '@expo/vector-icons';
import * as ImagePicker from 'expo-image-picker';
import { editImage, Edited } from './edit-store';
import { useState } from 'react';
import { ActivityIndicator, Alert, Image, KeyboardAvoidingView, Modal, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { closeNewPost, publish, usePosts } from './posts';
import { go } from './tabs-state';

export default function NewPost() {
  const { composing } = usePosts();
  const [image, setImage] = useState<Edited | null>(null);
  const [caption, setCaption] = useState('');
  const [busy, setBusy] = useState(false);

  function close() {
    if (busy) return;
    setImage(null);
    setCaption('');
    closeNewPost();
  }

  async function pick() {
    const result = await ImagePicker.launchImageLibraryAsync({ mediaTypes: ['images'], quality: 0.9, base64: true });
    if (result.canceled) return;
    const edited = await editImage(result.assets[0].base64!, false);
    if (edited) setImage(edited);
  }

  async function send() {
    if (!image) return Alert.alert('', 'اختار صورة أولاً');
    setBusy(true);
    try {
      await publish(image, caption);
      setImage(null);
      setCaption('');
      closeNewPost();
      go('index');
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    } finally {
      setBusy(false);
    }
  }

  return (
    <Modal visible={composing} animationType="slide" onRequestClose={close}>
      <SafeAreaView style={s.screen}>
        <View style={s.bar}>
          <Pressable onPress={close} hitSlop={12} accessibilityLabel="close">
            <Ionicons name="close" size={30} color="#FFFFFF" />
          </Pressable>
          <Text style={s.title}>منشور جديد</Text>
          <View style={{ width: 30 }} />
        </View>
        <KeyboardAvoidingView behavior="padding" style={{ flex: 1 }}>
          <ScrollView contentContainerStyle={s.content} keyboardShouldPersistTaps="handled">
            <Pressable style={[s.box, image && { aspectRatio: image.width / image.height, maxHeight: 420, width: undefined, alignSelf: 'center', height: Math.min(420, 340 * image.height / image.width) }]} onPress={pick}>
              {image
                ? <Image source={{ uri: `data:image/jpeg;base64,${image.base64}` }} style={s.image} />
                : <>
                    <Ionicons name="images-outline" size={52} color="#B26BFF" />
                    <Text style={s.hint}>اضغط لتختار صورة</Text>
                  </>}
            </Pressable>
            <TextInput style={s.input} placeholder="اكتب وصف..." placeholderTextColor="#A7A3C2" multiline maxLength={500} value={caption} onChangeText={setCaption} />
            <Pressable style={[s.button, (!image || busy) && s.off]} onPress={send} disabled={busy}>
              {busy ? <ActivityIndicator color="#FFFFFF" /> : <Text style={s.buttonText}>نشر</Text>}
            </Pressable>
          </ScrollView>
        </KeyboardAvoidingView>
      </SafeAreaView>
    </Modal>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A' },
  bar: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingHorizontal: 16, height: 58, borderBottomWidth: 1, borderColor: '#1C1838' },
  title: { color: '#FFFFFF', fontSize: 18, fontWeight: '800' },
  content: { padding: 16, gap: 14 },
  box: { width: '100%', aspectRatio: 1, borderRadius: 18, borderWidth: 1, borderStyle: 'dashed', borderColor: '#35305C', backgroundColor: '#0D0A24', alignItems: 'center', justifyContent: 'center', gap: 10, overflow: 'hidden' },
  image: { width: '100%', height: '100%' },
  hint: { color: '#A7A3C2', fontSize: 14 },
  input: { minHeight: 80, backgroundColor: '#0D0A24', color: '#FFFFFF', borderRadius: 14, borderWidth: 1, borderColor: '#2F6BFF', padding: 14, textAlign: 'right', textAlignVertical: 'top' },
  button: { height: 50, borderRadius: 14, backgroundColor: '#8B1CFF', alignItems: 'center', justifyContent: 'center' },
  off: { opacity: 0.5 },
  buttonText: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
});
