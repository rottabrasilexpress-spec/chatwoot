import { onBeforeUnmount } from 'vue';
import TasksAPI from 'dashboard/api/captain/tasks';

// Rotta: fixes Brazilian Portuguese spelling in a reply to the client after
// the agent stops typing. The fix is applied only when the text did not change
// meanwhile and only when it changed spelling, never numbers, links or layout.

export const SPELLING_DELAY_MS = 1500;
export const SPELLING_OPERATION = 'fix_spelling_pt_br';

const NUMBERS = /\d+/g;
const LINKS = /(https?:\/\/\S+|www\.\S+|\S+@\S+\.\S+)/gi;
const FORMATTING = /[*_~`>#]/g;

const listOf = (text, pattern) => (text.match(pattern) || []).join('|');
const words = text => text.split(/\s+/).filter(Boolean);
const plain = word => word.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();

const editDistance = (a, b) => {
  const row = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i += 1) {
    let previous = row[0];
    row[0] = i;
    for (let j = 1; j <= b.length; j += 1) {
      const current = row[j];
      row[j] = Math.min(
        row[j] + 1,
        row[j - 1] + 1,
        previous + (a[i - 1] === b[j - 1] ? 0 : 1)
      );
      previous = current;
    }
  }
  return row[b.length];
};

export const worthChecking = text => {
  const body = String(text || '').trim();
  if (body.length < 3 || !/\p{L}{2,}/u.test(body)) return false;
  // Canned responses (/atalho) and mentions (@nome) are being picked.
  if (body.startsWith('/') || /(^|\s)[@/]\S*$/.test(body)) return false;
  return true;
};

// Keeps the spaces the agent left around the text (a trailing space while typing).
export const keepEdges = (original, corrected) => {
  const leading = original.match(/^\s*/)[0];
  const trailing = original.match(/\s*$/)[0];
  return `${leading}${corrected.trim()}${trailing}`;
};

export const isSafeCorrection = (original, corrected) => {
  if (!corrected || !corrected.trim()) return false;
  if (listOf(original, NUMBERS) !== listOf(corrected, NUMBERS)) return false;
  if (listOf(original, LINKS) !== listOf(corrected, LINKS)) return false;
  if (listOf(original, FORMATTING) !== listOf(corrected, FORMATTING))
    return false;
  if (original.split('\n').length !== corrected.split('\n').length)
    return false;

  const before = words(original);
  const after = words(corrected);
  if (before.length !== after.length) return false;

  const changed = before.filter((word, index) => word !== after[index]);
  if (changed.length > Math.max(3, Math.ceil(before.length / 2))) return false;

  // Each changed word must still be the same word, only spelled right.
  return before.every((word, index) => {
    if (word === after[index]) return true;
    const a = plain(word);
    const b = plain(after[index]);
    return editDistance(a, b) <= Math.max(2, Math.ceil(a.length / 3));
  });
};

export function useRottaAutoSpelling({
  getMessage,
  setMessage,
  isEnabled,
  getConversationId,
}) {
  let timer = null;
  let controller = null;
  let lastChecked = '';

  const cancel = () => {
    clearTimeout(timer);
    timer = null;
    controller?.abort();
    controller = null;
  };

  const run = async text => {
    controller = new AbortController();
    try {
      const { data } = await TasksAPI.rewrite(
        {
          content: text,
          operation: SPELLING_OPERATION,
          conversationId: getConversationId(),
        },
        controller.signal
      );
      lastChecked = text;
      const corrected = keepEdges(text, String(data?.message || ''));
      if (getMessage() !== text || !isEnabled()) return;
      if (corrected === text || !isSafeCorrection(text, corrected)) return;

      lastChecked = corrected;
      setMessage(corrected);
    } catch {
      // A spelling check that fails leaves the agent's text as it is.
    } finally {
      controller = null;
    }
  };

  const schedule = () => {
    cancel();
    const text = getMessage();
    if (!isEnabled() || text === lastChecked || !worthChecking(text)) return;
    timer = setTimeout(() => run(text), SPELLING_DELAY_MS);
  };

  onBeforeUnmount(cancel);

  return { schedule, cancel };
}
