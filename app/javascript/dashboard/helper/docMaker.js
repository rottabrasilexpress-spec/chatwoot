import { reactive } from 'vue';

// The window where a contract, an inventory or a service order is checked,
// seen as a PDF, sent to ClickSign and followed, without opening the hub.
// There is a single one for the whole dashboard, like the document window.
export const docMaker = reactive({
  mounted: false,
  open: false,
  minimized: false,
  // Typed values, or a document on its way, that closing would lose.
  busy: false,
  type: 'contract',
  contactId: null,
  contact: null,
  conversationId: null,
  freightId: '',
  // The client's document a contract starts from ("Fazer contrato").
  messageId: null,
  // The person said it is still the move whose contract is signed.
  sameMove: false,
  // Changes on every opening, even of the same document.
  request: 0,
});

// false when another document is still being filled in: that one comes back
// to the front instead of being thrown away.
export const openDocMaker = ({
  type = 'contract',
  contact = null,
  contactId = contact?.id,
  conversationId = null,
  freightId = '',
  messageId = null,
} = {}) => {
  if (!contactId) return false;
  const same =
    docMaker.type === type &&
    docMaker.contactId === contactId &&
    docMaker.freightId === (freightId || '') &&
    docMaker.messageId === messageId;
  if (docMaker.open && docMaker.busy) {
    docMaker.minimized = false;
    return same;
  }
  Object.assign(docMaker, {
    mounted: true,
    open: true,
    minimized: false,
    busy: false,
    type,
    contactId,
    contact: contact || null,
    conversationId,
    freightId: freightId || '',
    messageId,
    sameMove: false,
    request: docMaker.request + 1,
  });
  return true;
};

export const closeDocMaker = () => {
  docMaker.open = false;
  docMaker.minimized = false;
  docMaker.busy = false;
};
