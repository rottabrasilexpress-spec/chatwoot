import { reactive, ref } from 'vue';
import rottaFollowUpAPI from 'dashboard/api/rottaFollowUp';

// The window "Quando vai ser a mudança?" (FutureMoveSheet.vue): opens by itself
// when somebody puts the label by hand, and from the card and the list.
export const futureMoveSheet = reactive({
  open: false,
  conversationId: null,
  name: '',
  row: null,
  suggestion: '',
});

// Grows when a date, a message or the queue changes, for the open screens.
export const futureMoveRevision = ref(0);

export const announceFutureMove = () => {
  futureMoveRevision.value += 1;
};

export const openFutureMove = ({
  conversationId,
  name = '',
  row = null,
  suggestion = '',
}) => {
  Object.assign(futureMoveSheet, {
    open: true,
    conversationId,
    name,
    row,
    suggestion,
  });
};

export const closeFutureMove = () => {
  futureMoveSheet.open = false;
};

export const futureMoveError = error =>
  error?.response?.data?.error ||
  'A fila não respondeu agora. Tente de novo daqui a pouco.';

export const futureMove = {
  list: async conversationId => {
    const { data } = await rottaFollowUpAPI.future(
      'list',
      conversationId ? { conversation_id: conversationId } : {}
    );
    return data?.rows || [];
  },
  set: async (conversationId, move) => {
    const { data } = await rottaFollowUpAPI.future('set', {
      conversation_id: conversationId,
      ...move,
    });
    announceFutureMove();
    return data?.row;
  },
  sendNow: async conversationId => {
    const { data } = await rottaFollowUpAPI.future('dispatch_now', {
      conversation_id: conversationId,
    });
    announceFutureMove();
    return data?.row;
  },
  leave: async conversationId => {
    await rottaFollowUpAPI.future('cancel', {
      conversation_id: conversationId,
    });
    announceFutureMove();
  },
};
