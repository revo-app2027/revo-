import { useState } from 'react';
import { Alert, Pressable, StyleSheet, Text, TextInput } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { supabase } from '../lib/supabase';

export default function Login() {
  const [mode, setMode] = useState<'login' | 'forgot' | 'code'>('login');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [code, setCode] = useState('');
  const [busy, setBusy] = useState(false);

  async function run(task: () => Promise<void>) {
    setBusy(true);
    try {
      await task();
    } catch (e: any) {
      Alert.alert('خطأ', e.message);
    }
    setBusy(false);
  }

  const signIn = () => run(async () => {
    const { error } = await supabase.auth.signInWithPassword({ email: email.trim(), password });
    if (error) throw error;
  });

  const signUp = () => run(async () => {
    const { error } = await supabase.auth.signUp({ email: email.trim(), password });
    if (error) throw error;
  });

  const sendCode = () => run(async () => {
    const { error } = await supabase.auth.resetPasswordForEmail(email.trim());
    if (error) throw error;
    setPassword('');
    setMode('code');
  });

  const changePassword = () => run(async () => {
    if (password.length < 6) throw new Error('كلمة السر لازم 6 أحرف على الأقل');
    const check = await supabase.auth.verifyOtp({ email: email.trim(), token: code.trim(), type: 'recovery' });
    if (check.error) throw check.error;
    const { error } = await supabase.auth.updateUser({ password });
    if (error) throw error;
    Alert.alert('تم', 'تغيّرت كلمة السر');
  });

  const main = mode === 'login' ? signIn : mode === 'forgot' ? sendCode : changePassword;
  const title = mode === 'login' ? 'تسجيل الدخول' : mode === 'forgot' ? 'ابعت الرمز' : 'غيّر كلمة السر';

  return (
    <SafeAreaView style={s.screen}>
      <Text style={s.logo}>👑 REVO</Text>
      <TextInput style={s.input} placeholder="الإيميل" placeholderTextColor="#A7A3C2"
        autoCapitalize="none" keyboardType="email-address" value={email} onChangeText={setEmail} />
      {mode === 'code' && (
        <>
          <Text style={s.link}>بعتنالك رمز، شوف الإيميل و Spam</Text>
          <TextInput style={s.input} placeholder="الرمز" placeholderTextColor="#A7A3C2"
            keyboardType="number-pad" value={code} onChangeText={setCode} />
        </>
      )}
      {mode !== 'forgot' && (
        <TextInput style={s.input} placeholder={mode === 'code' ? 'كلمة السر الجديدة' : 'كلمة السر'}
          placeholderTextColor="#A7A3C2" secureTextEntry value={password} onChangeText={setPassword} />
      )}
      <Pressable style={s.button} disabled={busy} onPress={main}>
        <Text style={s.text}>{busy ? '...' : title}</Text>
      </Pressable>
      {mode === 'login' ? (
        <>
          <Pressable disabled={busy} onPress={() => setMode('forgot')}>
            <Text style={s.link}>نسيت كلمة السر؟</Text>
          </Pressable>
          <Pressable disabled={busy} onPress={signUp}>
            <Text style={s.link}>إنشاء حساب جديد</Text>
          </Pressable>
        </>
      ) : (
        <Pressable disabled={busy} onPress={() => setMode('login')}>
          <Text style={s.link}>رجوع</Text>
        </Pressable>
      )}
    </SafeAreaView>
  );
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#05031A', justifyContent: 'center', padding: 24, gap: 14 },
  logo: { color: '#8B1CFF', fontSize: 44, fontWeight: '900', textAlign: 'center', marginBottom: 20 },
  input: { backgroundColor: '#0D0A24', color: '#FFFFFF', borderRadius: 14, borderWidth: 1, borderColor: '#2F6BFF', padding: 14, textAlign: 'right' },
  button: { backgroundColor: '#8B1CFF', borderRadius: 14, padding: 15, alignItems: 'center' },
  text: { color: '#FFFFFF', fontWeight: '700', fontSize: 16 },
  link: { color: '#A7A3C2', textAlign: 'center', padding: 8 },
});
