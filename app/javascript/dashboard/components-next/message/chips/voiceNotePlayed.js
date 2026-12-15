// Voice notes someone already played in this browser. Chatwoot has no
// "played" flag, so the new-voice-note dot is a per-browser memory, capped so
// the list never grows without bound.
const STORAGE_KEY = 'rotta:played-voice-notes';
const MAX_ENTRIES = 2000;

let played = null;

const load = () => {
  if (played) return played;
  try {
    const raw = window.localStorage?.getItem(STORAGE_KEY);
    played = new Set(raw ? JSON.parse(raw) : []);
  } catch {
    played = new Set();
  }
  return played;
};

export const isVoiceNotePlayed = key => !!key && load().has(String(key));

export const markVoiceNotePlayed = key => {
  if (!key) return;
  const set = load();
  set.delete(String(key));
  set.add(String(key));
  while (set.size > MAX_ENTRIES) set.delete(set.values().next().value);
  try {
    window.localStorage?.setItem(STORAGE_KEY, JSON.stringify([...set]));
  } catch {
    // Storage full or blocked: the dot just comes back next session.
  }
};
