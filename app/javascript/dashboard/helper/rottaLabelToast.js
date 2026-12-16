import { reactive } from 'vue';

// Short notices when someone adds or removes a label by hand, shown as a
// macOS-style notification banner (see RottaLabelToastHost.vue).
const LIFETIME_MS = 3200;
const MAX_VISIBLE = 4;

export const labelToasts = reactive({ items: [] });

let nextId = 1;

export const dismissLabelToast = id => {
  const index = labelToasts.items.findIndex(item => item.id === id);
  if (index >= 0) labelToasts.items.splice(index, 1);
};

export const showLabelToast = ({ action, title, color, danger = false }) => {
  nextId += 1;
  const id = nextId;
  labelToasts.items.unshift({ id, action, title, color, danger });
  if (labelToasts.items.length > MAX_VISIBLE) labelToasts.items.pop();
  setTimeout(() => dismissLabelToast(id), LIFETIME_MS);
  return id;
};
