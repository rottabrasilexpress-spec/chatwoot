import { reactive } from 'vue';

// The pop-up where a person says whether the client is moving again or the
// documents of this move have to be made once more. A single one for the whole
// dashboard, over the window that asked for it.
export const moveDialog = reactive({
  open: false,
  contactId: null,
  contact: null,
  conversationId: null,
  freightId: '',
  // 'new' or 'clear' already chosen; 'undo' takes a new move back.
  choice: '',
  // The client's document "Fazer contrato" was clicked on.
  messageId: null,
  request: 0,
});

export const openMoveDialog = ({
  contact = null,
  contactId = contact?.id,
  conversationId = null,
  freightId = '',
  choice = '',
  messageId = null,
} = {}) => {
  if (!contactId || !freightId) return;
  Object.assign(moveDialog, {
    open: true,
    contactId,
    contact,
    conversationId,
    freightId,
    choice,
    messageId,
    request: moveDialog.request + 1,
  });
};

export const closeMoveDialog = () => {
  moveDialog.open = false;
};
