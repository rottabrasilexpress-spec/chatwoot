import { computed, ref, watch } from 'vue';
import { isFreshlyPaid } from 'dashboard/helper/rottaFinish';

const SEEN_KEY = 'rotta_finish_asked';
const SEEN_LIMIT = 60;

const readSeen = () => {
  try {
    return JSON.parse(window.localStorage.getItem(SEEN_KEY)) || [];
  } catch {
    return [];
  }
};
const keyOf = row => `${row.id}:${row.finish.paid_on || ''}`;

// Which client opens the pop-up of the last payment: each one once in this
// browser. Afterwards the question stays in the corner card.
export const useFinishPopup = (rows, today, loaded) => {
  const id = ref(null);
  const row = computed(
    () => rows.value.find(item => item.id === id.value) || null
  );
  let known = null;

  const next = () => {
    // Who was already there in the first answer did not arrive now.
    if (!loaded.value) return;
    const seen = readSeen();
    const arrived = item => known && !known.has(item.id);
    const found = rows.value.find(
      item =>
        item.finish.paid &&
        !seen.includes(keyOf(item)) &&
        (arrived(item) || isFreshlyPaid(item, today.value))
    );
    known = new Set([...(known || []), ...rows.value.map(item => item.id)]);
    if (!found) return;
    id.value = found.id;
    try {
      window.localStorage.setItem(
        SEEN_KEY,
        JSON.stringify([...seen, keyOf(found)].slice(-SEEN_LIMIT))
      );
    } catch {
      // Without storage it may ask again after a reload.
    }
  };
  // What is open is not replaced; taken back elsewhere, it closes by itself.
  watch(
    [rows, loaded],
    () => {
      if (!row.value) {
        id.value = null;
        next();
      }
    },
    { immediate: true }
  );
  const close = () => {
    id.value = null;
  };
  return { row, close };
};
