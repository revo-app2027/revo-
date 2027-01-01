import { useState } from 'react';
import { Alert, Image, Pressable, StyleSheet, Text, TextInput } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { supabase } from '../lib/supabase';
import { img } from './icons';

// رسائل الخطأ بالعربي
function arabic(message: string) {
  if (/invalid login credentials/i.test(message)) return 'الإيميل أو كلمة السر غلط';
  if (/already registered/i.test(message)) return 'هالإيميل إلو حساب، سجل دخول';
  if (/password should be/i.test(message)) return 'كلمة السر ضعيفة، لازم 6 أحرف على الأقل';
  if (/email/i.test(message) && /invalid|validate/i.test(message)) return 'الإيميل مو صحيح';
  if (/rate limit|security purposes/i.test(message)) return 'محاولات كتير، استنى شوي وجرب';
  if (/network/i.test(message)) return 'ما في اتصال بالإنترنت';
  if (/expired|invalid.*token|token.*invalid/i.test(message)) return 'الرمز غلط أو منتهي';
  return message;
}

export default function Login() {
  const [mode, setMode] = useState<'login' | 'signup' | 'forgot' | 'code'>('login');
  const [username, setUsername] = useState('');
  const [name, setName] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [code, setCode] = useState('');
  const [busy, setBusy] = useState(false);

  async function run(task: () => Promise<void>) {
    setBusy(true);
    try {
      await task();
    } catch (e: any) {
      Alert.alert('خطأ', arabic(e.message));
    }
    setBusy(false);
  }

  const signIn = () => run(async () => {
    if (!email.trim() || !password) throw new Error('اكتب الإيميل وكلمة السر');
    const { error } = await supabase.auth.signInWithPassword({ email: email.trim(), password });
    if (error) throw error;
  });

  const signUp = () => run(async () => {
    const user = username.trim().toLowerCase();
    if (!/^[a-z0-9_.]{3,20}$/.test(user)) throw new Error('اسم المستخدم: من 3 لـ 20، أحرف إنكليزية وأرقام و _ و . بس');
    if (!email.trim()) throw new Error('اكتب الإيميل');
    if (password.length < 6) throw new Error('كلمة السر لازم 6 أحرف على الأقل');
    const free = await supabase.rpc('username_available', { u: user });
    if (free.error) throw free.error;
    if (!free.data) throw new Error('اسم المستخدم محجوز، جرب غيره');
    const { data, error } = await supabase.auth.signUp({ email: email.trim(), password });
    if (error) throw error;
    if (data.session && data.user) {
      const profile = await supabase.from('profiles').upsert({ id: data.user.id, username: user, name: name.trim() });
      if (profile.error) throw new Error('انعمل الحساب، بس حط اسم المستخدم من تعديل الملف');
    }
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

  const main = mode === 'login' ? signIn : mode === 'signup' ? signUp : mode === 'forgot' ? sendCode : changePassword;
  const title = mode === 'login' ? 'تسجيل الدخول' : mode === 'signup' ? 'إنشاء الحساب' : mode === 'forgot' ? 'ابعت الرمز' : 'غيّر كلمة السر';

  return (
    <SafeAreaView style={s.screen}>
      <Image source={{ uri: img.logo }} style={s.logo} resizeMode="contain" />
      {mode === 'signup' && (
        <>
          <TextInput style={s.input} placeholder="اسم المستخدم (بالإنكليزي)" placeholderTextColor="#A7A3C2"
            autoCapitalize="none" autoCorrect={false} value={username} onChangeText={setUsername} />
          <TextInput style={s.input} placeholder="الاسم" placeholderTextColor="#A7A3C2" value={name} onChangeText={setName} />
        </>
      )}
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
          <Pressable disabled={busy} onPress={() => setMode('signup')}>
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
  logo: { alignSelf: 'center', width: 220, height: 70, marginBottom: 20 },
  input: { backgroundColor: '#0D0A24', color: '#FFFFFF', borderRadius: 14, borderWidth: 1, borderColor: '#2F6BFF', padding: 14, textAlign: 'right' },
  button: { backgroundColor: '#8B1CFF', borderRadius: 14, padding: 15, alignItems: 'center' },
  text: { color: '#FFFFFF', fontWeight: '700', fontSize: 16 },
  link: { color: '#A7A3C2', textAlign: 'center', padding: 8 },
});
