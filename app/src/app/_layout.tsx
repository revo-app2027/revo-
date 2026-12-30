import { Session } from '@supabase/supabase-js';
import { Stack } from 'expo-router';
import { useEffect, useState } from 'react';
import Login from '../components/login';
import { supabase } from '../lib/supabase';

export default function Layout() {
  const [session, setSession] = useState<Session | null>(null);

  useEffect(() => {
    const { data } = supabase.auth.onAuthStateChange((_event, value) => setSession(value));
    return () => data.subscription.unsubscribe();
  }, []);

  if (!session) return <Login />;
  return <Stack screenOptions={{ headerShown: false }} />;
}
