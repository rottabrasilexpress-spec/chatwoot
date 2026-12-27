import { computed, reactive } from 'vue';

// Edits of "Perfil da mudança" left unsaved when the person went to another
// conversation or closed the profile. Nothing is thrown away before asking.
// The same profile opening again at once (from window to side panel) takes
// its edits back, so the question waits a moment.
export const ASK_DELAY_MS = 300;

const drafts = reactive({});
// Clients whose profile is open with something typed and not saved.
const editing = reactive(new Set());
const timers = new Map();

export const keepProfileDraft = ({ contactId, name = '', changed }) => {
  if (!contactId || !Object.keys(changed || {}).length) return;
  clearTimeout(timers.get(contactId));
  drafts[contactId] = { contactId, name, changed, ask: false };
  timers.set(
    contactId,
    setTimeout(() => {
      timers.delete(contactId);
      if (drafts[contactId]) drafts[contactId].ask = true;
    }, ASK_DELAY_MS)
  );
};

export const takeProfileDraft = contactId => {
  const draft = drafts[contactId];
  if (!draft) return null;
  clearTimeout(timers.get(contactId));
  timers.delete(contactId);
  delete drafts[contactId];
  return draft;
};

export const setProfileEditing = (contactId, on) => {
  if (!contactId) return;
  if (on) editing.add(contactId);
  else editing.delete(contactId);
};

export const hasUnsavedProfile = contactId =>
  editing.has(contactId) || Boolean(drafts[contactId]);

export const pendingProfileDraft = computed(
  () => Object.values(drafts).find(draft => draft.ask) || null
);
