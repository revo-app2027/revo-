import 'react-native-url-polyfill/auto';
import AsyncStorage from '@react-native-async-storage/async-storage';
import { createClient } from '@supabase/supabase-js';

export const supabase = createClient(
  'https://nflskpuqgoiqddhiwxga.supabase.co',
  'sb_publishable_CuKqJvo0fqTnecZKDd9paw_6QKruZNE',
  { auth: { storage: AsyncStorage, persistSession: true, autoRefreshToken: true, detectSessionInUrl: false } }
);
