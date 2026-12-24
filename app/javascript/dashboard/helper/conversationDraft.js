import { nextTick } from 'vue';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { useAlert } from 'dashboard/composables';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { REPLY_EDITOR_MODES } from 'dashboard/components/widgets/WootWriter/constants';

// Leaves a ready text in the message field of a conversation, opening it first
// when it is another one. Sending is always the agent's click, and a message
// somebody has already begun is never written over.
export const draftInConversation = async (
  { store, router },
  { conversationId, text }
) => {
  const accountId = store.getters.getCurrentAccountId;
  const { currentRoute } = router;
  const isOpen =
    Number(store.getters.getSelectedChat?.id) === Number(conversationId) &&
    Number(currentRoute.value.params.conversation_id) ===
      Number(conversationId);

  if (isOpen) {
    let inserted = false;
    emitter.emit(BUS_EVENTS.INSERT_CONVERSATION_AI_BRIEF_DRAFT, {
      conversationId,
      text,
      onInserted: () => {
        inserted = true;
        useAlert('Mensagem no campo de texto. Confira e envie.');
      },
    });
    return inserted;
  }

  const key = `draft-${conversationId}-${REPLY_EDITOR_MODES.REPLY}`;
  const begun = store.getters['draftMessages/get'](key).trim();
  if (!begun) await store.dispatch('draftMessages/set', { key, message: text });
  await router.push(
    frontendURL(`accounts/${accountId}/conversations/${conversationId}`)
  );
  await nextTick();
  if (!begun) {
    useAlert('Mensagem no campo de texto. Confira e envie.');
    return true;
  }
  try {
    await copyTextToClipboard(text);
    useAlert('Já há um texto no campo. A mensagem foi copiada: é só colar.');
  } catch {
    useAlert('Já há um texto no campo desta conversa. Envie ou apague antes.');
  }
  return false;
};
