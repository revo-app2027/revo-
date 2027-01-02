import { Directory, File, Paths } from 'expo-file-system';
import type { Draft, Edit, Meta } from './reels-store';

// مسودة وحدة محفوظة على الهاتف
const index = () => new File(Paths.document, 'reel-draft.json');
type Saved = { folder: string; draft: Draft; edit: Edit; meta: Meta };

export function hasDraft() {
  try { return index().exists; } catch { return false; }
}

export async function readDraft(): Promise<Saved | null> {
  try {
    const saved: Saved = JSON.parse(await index().text());
    return new File(saved.draft.uri).exists ? saved : null;
  } catch {
    return null;
  }
}

export function deleteDraft(keep = '') {
  try {
    for (const item of Paths.document.list()) {
      if (item instanceof Directory && item.name.startsWith('reel-draft-') && !item.name.startsWith(keep || '-')) item.delete();
    }
    if (!keep && index().exists) index().delete();
  } catch {
    // ما في شي لينحذف
  }
}

export async function writeDraft(draft: Draft, edit: Edit, meta: Meta) {
  // مجلد جديد كل مرة، حتى ما نمحي ملفات المسودة القديمة قبل ما ننسخها
  const folder = `reel-draft-${Date.now()}`;
  const dir = new Directory(Paths.document, folder);
  dir.create({ intermediates: true, idempotent: true });
  const keep = async (uri: string, name: string) => {
    const target = new File(dir, name + (uri.match(/\.\w{2,5}$/)?.[0] ?? ''));
    await new File(uri).copy(target);
    return target.uri;
  };
  const uri = await keep(draft.uri, 'video');
  const audio = [];
  for (const clip of edit.audio) audio.push({ ...clip, url: await keep(clip.url, `audio-${clip.id}`) });
  const saved: Saved = { folder, draft: { uri, duration: draft.duration, mime: draft.mime }, edit: { ...edit, audio }, meta };
  index().write(JSON.stringify(saved));
  deleteDraft(folder);
}
