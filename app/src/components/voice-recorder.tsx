import { Ionicons } from '@expo/vector-icons';
import { RecordingPresets, requestRecordingPermissionsAsync, setAudioModeAsync, useAudioRecorder } from 'expo-audio';
import { useEffect, useRef, useState } from 'react';
import { Alert, Pressable, StyleSheet, Text, View } from 'react-native';

type Props = {
  maxSeconds: number;
  onStart: () => void;
  onDone: (uri: string | null, seconds: number) => void;
  onClose: () => void;
};

export default function VoiceRecorder({ maxSeconds, onStart, onDone, onClose }: Props) {
  const recorder = useAudioRecorder(RecordingPresets.HIGH_QUALITY);
  const [recording, setRecording] = useState(false);
  const [seconds, setSeconds] = useState(0);
  const began = useRef(0);
  const working = useRef(false);

  async function start() {
    if (working.current) return;
    working.current = true;
    try {
      const permission = await requestRecordingPermissionsAsync();
      if (!permission.granted) return Alert.alert('الميكروفون', 'لازم تسمح للتطبيق يستعمل الميكروفون');
      await setAudioModeAsync({ allowsRecording: true, playsInSilentMode: true });
      await recorder.prepareToRecordAsync();
      recorder.record();
      began.current = Date.now();
      setSeconds(0);
      setRecording(true);
      onStart();
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    } finally {
      working.current = false;
    }
  }

  async function stop() {
    if (working.current) return;
    working.current = true;
    const length = (Date.now() - began.current) / 1000;
    try {
      await recorder.stop();
      await setAudioModeAsync({ allowsRecording: false, playsInSilentMode: true });
      setRecording(false);
      onDone(length >= 0.5 ? recorder.uri : null, Math.min(length, maxSeconds));
    } catch (e: any) {
      setRecording(false);
      onDone(null, 0);
      Alert.alert('خطأ', e.message);
    } finally {
      working.current = false;
    }
  }

  const latestStop = useRef(stop);
  useEffect(() => { latestStop.current = stop; });

  // بيوقف لحاله لما يخلص الفيديو
  useEffect(() => {
    if (!recording) return;
    const timer = setInterval(() => {
      const passed = (Date.now() - began.current) / 1000;
      setSeconds(passed);
      if (passed >= maxSeconds) latestStop.current();
    }, 100);
    return () => clearInterval(timer);
  }, [recording, maxSeconds]);

  return (
    <View style={s.box}>
      <Text style={s.title}>{recording ? `عم يسجل... ${seconds.toFixed(1)}s` : 'التعليق الصوتي'}</Text>
      <Text style={s.hint}>{recording ? 'اضغط المربع لتوقف' : 'التسجيل بيبدأ من محل المؤشر بالفيديو'}</Text>
      <Pressable style={[s.mic, recording && s.stop]} onPress={recording ? stop : start} accessibilityLabel="record">
        <Ionicons name={recording ? 'stop' : 'mic'} size={32} color="#FFFFFF" />
      </Pressable>
      {!recording && <Pressable onPress={onClose} hitSlop={10}><Text style={s.hint}>إغلاق</Text></Pressable>}
    </View>
  );
}

const s = StyleSheet.create({
  box: { position: 'absolute', left: 0, right: 0, bottom: 0, alignItems: 'center', gap: 10, padding: 18, backgroundColor: '#0D1421', borderTopLeftRadius: 24, borderTopRightRadius: 24, borderTopWidth: 1.5, borderColor: '#1C73FF' },
  title: { color: '#FFFFFF', fontSize: 16, fontWeight: '800' },
  hint: { color: '#A3ADC2', fontSize: 12.5 },
  mic: { width: 68, height: 68, borderRadius: 34, backgroundColor: '#1C73FF', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 16px #1C73FF88' },
  stop: { backgroundColor: '#FF3B6B', boxShadow: '0 0 16px #FF3B6B88' },
});
