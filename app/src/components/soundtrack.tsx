import { createAudioPlayer, useAudioPlayer } from 'expo-audio';
import { useEffect } from 'react';

// صوت مضاف فوق الفيديو: مقطع من الهاتف أو تعليق صوتي. start بتوقيت الفيديو، و length طول الصوت
export type Clip = { id: number; url: string; start: number; length: number; kind: 'music' | 'voice'; name: string; mime: string };

type Props = { time: number; playing: boolean; speed: number };

function ClipPlayer({ clip, time, playing, speed }: Props & { clip: Clip }) {
  const player = useAudioPlayer(clip.url);
  useEffect(() => {
    const offset = (time - clip.start) / speed;
    if (!playing || offset < 0 || offset >= clip.length) {
      if (player.playing) player.pause();
      return;
    }
    // منصلح التأخير بس إذا صار واضح، حتى ما يقطّع الصوت
    if (Math.abs(player.currentTime - offset) > 0.35) player.seekTo(offset).catch(() => {});
    if (!player.playing) player.play();
  }, [player, clip.start, clip.length, time, playing, speed]);
  return null;
}

export default function Soundtrack({ clips, ...rest }: Props & { clips: Clip[] }) {
  if (!Array.isArray(clips)) return null;
  return <>{clips.map((clip) => <ClipPlayer key={clip.id} clip={clip} {...rest} />)}</>;
}

export async function audioLength(uri: string) {
  const player = createAudioPlayer(uri);
  try {
    for (let i = 0; i < 50; i++) {
      if (player.isLoaded && player.duration > 0) return player.duration;
      await new Promise((done) => setTimeout(done, 100));
    }
    return 0;
  } finally {
    player.remove();
  }
}
