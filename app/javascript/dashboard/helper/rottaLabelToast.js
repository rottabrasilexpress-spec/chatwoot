import { reactive } from 'vue';

// Short notices about labels, shown as a macOS-style notification banner (see
// RottaLabelToastHost.vue): one per label an agent adds or removes by hand,
// and one with the whole change when a contract closes the client.
const LIFETIME_MS = 3200;
const SWAP_LIFETIME_MS = 8000;
const MAX_VISIBLE = 4;

export const labelToasts = reactive({ items: [] });

let nextId = 1;
const timers = new Map();

export const dismissLabelToast = id => {
  clearTimeout(timers.get(id));
  timers.delete(id);
  const index = labelToasts.items.findIndex(item => item.id === id);
  if (index >= 0) labelToasts.items.splice(index, 1);
};

// The pointer over a notice keeps it on the screen.
export const holdLabelToast = id => {
  clearTimeout(timers.get(id));
  timers.delete(id);
};

export const releaseLabelToast = id => {
  const item = labelToasts.items.find(entry => entry.id === id);
  if (!item || timers.has(id)) return;
  timers.set(
    id,
    setTimeout(() => dismissLabelToast(id), item.lifetime)
  );
};

// The time only counts while the chat is on the screen: "Fazer contrato" opens
// the hub in another tab, and the notice must still be there on the way back.
const startWhenVisible = id => {
  if (!document.hidden) {
    releaseLabelToast(id);
    return;
  }
  const onVisible = () => {
    if (document.hidden) return;
    document.removeEventListener('visibilitychange', onVisible);
    releaseLabelToast(id);
  };
  document.addEventListener('visibilitychange', onVisible);
};

const push = item => {
  nextId += 1;
  const id = nextId;
  labelToasts.items.unshift({ id, ...item });
  if (labelToasts.items.length > MAX_VISIBLE)
    dismissLabelToast(labelToasts.items[labelToasts.items.length - 1].id);
  startWhenVisible(id);
  return id;
};

export const showLabelToast = ({ action, title, color, danger = false }) =>
  push({ action, title, color, danger, lifetime: LIFETIME_MS });

/**
 * The labels of a client changed together, by the contract.
 * @param {Object} change - names of the labels, already { title, color }
 * @returns {number|null} The notice, or null when nothing changed
 */
export const showLabelSwap = ({
  contactName = '',
  reason = 'sent',
  added = [],
  removed = [],
  kept = [],
}) => {
  if (!added.length && !removed.length) return null;
  return push({
    action: 'swap',
    contactName,
    reason,
    added,
    removed,
    kept,
    lifetime: SWAP_LIFETIME_MS,
  });
};
