import { reactive } from 'vue';

// The window of one hub document (contract, service order or inventory).
// There is a single one for the whole dashboard: the header, the profile, the
// timeline and the pop-ups all open this one, for the client they show.
export const hubDocWindow = reactive({
  // Turns true on the first use, so nothing is loaded before that.
  mounted: false,
  open: false,
  minimized: false,
  contactId: null,
  // What the opener had on screen, until the store has the full contact.
  contact: null,
  conversationId: null,
  freightId: '',
  docKey: 'contract',
  // Days known by who opened it, for a client without a freight on the hub.
  dates: {},
  // Label "Clientes Fechados" where the window was opened from.
  closed: false,
  // Changes on every opening, even of the same document.
  request: 0,
  // The driver's papers asked for by another window ({ contact, freightId,
  // next: the document to go on with }).
  driverSheet: null,
});

export const openHubDoc = ({
  contact = null,
  contactId = contact?.id,
  conversationId = null,
  freightId = '',
  docKey = 'contract',
  closed = false,
  dates = {},
} = {}) => {
  if (!contactId) return;
  Object.assign(hubDocWindow, {
    mounted: true,
    minimized: false,
    contactId,
    contact: contact || null,
    conversationId,
    freightId: freightId || '',
    docKey: docKey || 'contract',
    closed,
    dates,
    request: hubDocWindow.request + 1,
  });
};

export const openDriverSheet = request => {
  hubDocWindow.mounted = true;
  hubDocWindow.driverSheet = request;
};

export const closeHubDoc = () => {
  hubDocWindow.open = false;
  hubDocWindow.minimized = false;
};
