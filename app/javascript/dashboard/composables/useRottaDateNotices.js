import { shallowRef } from 'vue';

// "A coleta da Maria mudou para sábado": one card per client, pushed by
// Rotta::Calendar::DateChange when the AI reads a new day in the conversation.
// It stays until somebody closes it, like the changes of the documents.
export const MAX_DATE_NOTICES = 4;
export const dateNotices = shallowRef([]);

export const pushDateNotice = data => {
  const changes = Array.isArray(data?.changes)
    ? data.changes.filter(change => change?.id && change?.kind)
    : [];
  if (!data?.conversation_id || !changes.length) return;

  const notice = {
    key: `${data.conversation_id}-${changes[0].id}`,
    accountId: data.account_id,
    id: data.conversation_id,
    name: String(data.contact_name || '').trim(),
    photo: data.photo || '',
    changes,
  };
  dateNotices.value = [
    notice,
    ...dateNotices.value.filter(({ id }) => id !== notice.id),
  ].slice(0, MAX_DATE_NOTICES);
};

export const dismissDateNotice = key => {
  dateNotices.value = dateNotices.value.filter(notice => notice.key !== key);
};
