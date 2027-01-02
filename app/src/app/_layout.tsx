import { Session } from '@supabase/supabase-js';
import { useEffect, useState } from 'react';
import { BackHandler, StyleSheet, View } from 'react-native';
import Chat from '../components/chat';
import { clearChats, watchMessages } from '../components/chats';
import Comments from '../components/comments';
import Login from '../components/login';
import { clearReels } from '../components/reels-store';
import VideoEditor from '../components/video-editor';
import { clearStories } from '../components/stories';
import StoryViewer from '../components/story-viewer';
import NewPost from '../components/new-post';
import PhotoEditor from '../components/photo-editor';
import { clearPosts } from '../components/posts';
import TabBar from '../components/tab-bar';
import UserView from '../components/user-view';
import { go, useTab } from '../components/tabs-state';
import { supabase } from '../lib/supabase';
import Home from './index';
import Messages from './messages';
import Profile from './profile';
import Reels from './reels';
import Search from './search';

const screens = [['index', Home], ['profile', Profile], ['search', Search], ['messages', Messages], ['reels', Reels]] as const;

export default function Layout() {
  const [session, setSession] = useState<Session | null>(null);
  const tab = useTab();

  useEffect(() => {
    const { data } = supabase.auth.onAuthStateChange((event, value) => {
      if (event === 'SIGNED_OUT') { go('index'); clearPosts(); clearChats(); clearStories(); clearReels(); }
      setSession(value);
    });
    return () => data.subscription.unsubscribe();
  }, []);

  const userId = session?.user.id;
  useEffect(() => (userId ? watchMessages() : undefined), [userId]);

  // زر الرجوع بالأندرويد يرجع للرئيسية
  useEffect(() => {
    const back = BackHandler.addEventListener('hardwareBackPress', () => {
      if (tab === 'index') return false;
      go('index');
      return true;
    });
    return () => back.remove();
  }, [tab]);

  if (!session) return <Login />;

  // كل الصفحات تبقى محمّلة، فالتنقل بينها فوري
  return (
    <View style={s.app}>
      {screens.map(([name, Screen]) => (
        <View key={name} style={[s.page, name !== tab && s.hidden]}>
          <Screen />
        </View>
      ))}
      <TabBar />
      <NewPost />
      <Comments />
      <UserView />
      <Chat />
      <StoryViewer />
      <PhotoEditor />
      <VideoEditor />
    </View>
  );
}

const s = StyleSheet.create({
  app: { flex: 1, backgroundColor: '#050B18' },
  page: { flex: 1 },
  hidden: { display: 'none' },
});
