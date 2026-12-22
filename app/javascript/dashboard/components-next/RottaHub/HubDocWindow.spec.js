import { flushPromises, mount } from '@vue/test-utils';
import { createStore } from 'vuex';
import HubDocWindow from './HubDocWindow.vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { useAlert } from 'dashboard/composables';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import {
  closeHubDoc,
  hubDocWindow,
  openHubDoc,
} from 'dashboard/helper/hubDocWindow';

vi.mock('dashboard/api/rottaHub', () => ({
  default: {
    freightDriver: vi.fn(),
    unlinkFreightDriver: vi.fn(),
    remind: vi.fn(),
    lastReminder: vi.fn(() => Promise.resolve({ data: {} })),
    driverPhoto: vi.fn(() => Promise.resolve({ data: null })),
    anttStatus: vi.fn(() => Promise.resolve({ data: {} })),
  },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
const push = vi.fn();
vi.mock('vue-router', () => ({ useRouter: () => ({ push }) }));

const WindowStub = {
  name: 'RottaWindow',
  props: ['label', 'minimized'],
  emits: ['close', 'update:minimized'],
  methods: { focus: vi.fn() },
  template:
    '<div data-window><slot name="center" /><slot name="actions" /><slot /></div>',
};

const openSheet = vi.fn();
const restoreSheet = vi.fn();
let sheetBusy = false;
const SheetStub = {
  name: 'InventorySheet',
  props: ['contact'],
  methods: {
    open: openSheet,
    restore: restoreSheet,
    isBusy: () => sheetBusy,
  },
  template: '<div data-sheet />',
};

const FREIGHT = 'f0f0f0f0-0000-4000-8000-000000000001';
const contact = {
  id: 77,
  custom_attributes: {
    rotta_hub: {
      linked: true,
      hub_url: 'https://hub.test',
      freights: [
        {
          id: FREIGHT,
          collection_date: '2026-12-16',
          docs: {
            contract: { state: 'signed' },
            inventory: { state: 'waiting', signers: [] },
          },
        },
      ],
    },
  },
};

const withDocs = docs => {
  const copy = JSON.parse(JSON.stringify(contact));
  copy.custom_attributes.rotta_hub.freights[0].docs = docs;
  return copy;
};

let stored = {};
let selectedChat = { id: 501 };
const showContact = vi.fn();
let mounted = null;
const openWindow = (
  docKey,
  { closed = true, person = contact, ...rest } = {}
) => {
  mounted?.unmount();
  openHubDoc({
    contact: person,
    conversationId: 501,
    freightId: FREIGHT,
    docKey,
    closed,
    ...rest,
  });
  mounted = mount(HubDocWindow, {
    global: {
      plugins: [
        createStore({
          getters: {
            'contacts/getContact': () => id => stored[id],
            getSelectedChat: () => selectedChat,
            getCurrentAccountId: () => 1,
          },
          actions: { 'contacts/show': showContact },
        }),
      ],
      stubs: {
        RottaWindow: WindowStub,
        InventorySheet: SheetStub,
        DriverGroupCard: true,
        GoogleMapsButton: true,
        Avatar: true,
      },
    },
  });
  return mounted;
};
const button = (wrapper, label) =>
  wrapper.findAll('button').find(item => item.text().includes(label));

beforeEach(() => {
  closeHubDoc();
  stored = {};
  selectedChat = { id: 501 };
  sheetBusy = false;
  showContact.mockReset();
  push.mockReset();
});

describe('HubDocWindow — driver of the freight', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    RottaHubAPI.freightDriver.mockResolvedValue({
      data: {
        driver: {
          name: 'Dermir Souza',
          plate: 'ABC1D23',
          model: 'Mercedes-Benz 915C',
        },
        files: 3,
      },
    });
    RottaHubAPI.unlinkFreightDriver.mockResolvedValue({ data: { ok: true } });
  });

  it('shows the linked driver on an inventory already sent', async () => {
    const wrapper = openWindow('inventory');
    await flushPromises();
    expect(RottaHubAPI.freightDriver).toHaveBeenCalledWith(77, FREIGHT);
    expect(wrapper.text()).toContain('Dermir Souza');
    expect(wrapper.text()).toContain('ABC1D23 · Mercedes-Benz 915C');
  });

  it('asks before unlinking and unlinks only after the confirmation', async () => {
    const wrapper = openWindow('inventory');
    await flushPromises();
    await button(wrapper, 'ROTTA_HUB.INVENTORY.LINKED.UNLINK').trigger('click');
    expect(RottaHubAPI.unlinkFreightDriver).not.toHaveBeenCalled();
    expect(wrapper.find('[role="alertdialog"]').exists()).toBe(true);

    await button(wrapper, 'ROTTA_HUB.INVENTORY.LINKED.CANCEL').trigger('click');
    expect(wrapper.find('[role="alertdialog"]').exists()).toBe(false);
    expect(RottaHubAPI.unlinkFreightDriver).not.toHaveBeenCalled();

    await button(wrapper, 'ROTTA_HUB.INVENTORY.LINKED.UNLINK').trigger('click');
    await button(wrapper, 'ROTTA_HUB.INVENTORY.LINKED.CONFIRM').trigger(
      'click'
    );
    await flushPromises();
    expect(RottaHubAPI.unlinkFreightDriver).toHaveBeenCalledWith(77, FREIGHT);
    expect(wrapper.text()).toContain('ROTTA_HUB.DIALOG.DRIVER_DONE');
    expect(button(wrapper, 'ROTTA_HUB.DIALOG.DRIVER_NEW')).toBeTruthy();
  });

  it('keeps the driver and says why when the unlink fails', async () => {
    RottaHubAPI.unlinkFreightDriver.mockRejectedValue({
      response: { data: { error: 'Frete não encontrado no hub.' } },
    });
    const wrapper = openWindow('inventory');
    await flushPromises();
    await button(wrapper, 'ROTTA_HUB.INVENTORY.LINKED.UNLINK').trigger('click');
    await button(wrapper, 'ROTTA_HUB.INVENTORY.LINKED.CONFIRM').trigger(
      'click'
    );
    await flushPromises();
    expect(useAlert).toHaveBeenCalledWith('Frete não encontrado no hub.');
    expect(wrapper.text()).toContain('Dermir Souza');
  });

  it('does not show the driver on the contract or without label and contract', async () => {
    openWindow('contract');
    await flushPromises();
    expect(RottaHubAPI.freightDriver).not.toHaveBeenCalled();

    openWindow('inventory', {
      closed: false,
      person: withDocs({ contract: { state: 'expired' } }),
    });
    await flushPromises();
    expect(RottaHubAPI.freightDriver).not.toHaveBeenCalled();
  });
});

describe('HubDocWindow — inventory filled in the chat', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    RottaHubAPI.freightDriver.mockResolvedValue({
      data: { driver: null, files: 0 },
    });
  });

  const openInventory = async (closed, docs) => {
    const wrapper = openWindow('inventory', {
      closed,
      person: withDocs(docs),
    });
    await flushPromises();
    return wrapper;
  };

  it('opens the sheet for a closed client (label)', async () => {
    await openInventory(true, {});
    expect(openSheet).toHaveBeenCalledTimes(1);
    expect(hubDocWindow.open).toBe(false);
  });

  // Luiza, #8048: contract signed on ClickSign, label "clientes-fechados"
  // never added. The inventory must not depend on the label.
  it.each(['sending', 'sent', 'viewed', 'partial', 'signed'])(
    'opens the sheet without the label when the contract is %s',
    async state => {
      await openInventory(false, {
        contract: { state },
        inventory: { state: 'missing' },
      });
      expect(openSheet).toHaveBeenCalledTimes(1);
      expect(openSheet.mock.calls[0][0].id).toBe(FREIGHT);
      expect(hubDocWindow.open).toBe(false);
    }
  );

  it.each(['refused', 'expired', 'failed', 'canceled', 'archived'])(
    'opens the sheet again when the inventory sent before is %s',
    async state => {
      await openInventory(false, {
        contract: { state: 'signed' },
        inventory: { state },
      });
      expect(openSheet).toHaveBeenCalledTimes(1);
    }
  );

  it('shows the driver of an inventory sent from the hub, without the label', async () => {
    await openInventory(false, {
      contract: { state: 'signed' },
      inventory: { state: 'sent', signers: [] },
    });
    expect(openSheet).not.toHaveBeenCalled();
    expect(hubDocWindow.open).toBe(true);
    expect(RottaHubAPI.freightDriver).toHaveBeenCalledWith(77, FREIGHT);
  });

  it('never leaves the agent without a way to fill it in the chat', async () => {
    const wrapper = await openInventory(false, {
      contract: { state: 'expired' },
    });
    expect(hubDocWindow.open).toBe(true);
    await button(wrapper, 'ROTTA_HUB.INVENTORY.FILL_IN_CHAT').trigger('click');
    await flushPromises();
    expect(openSheet).toHaveBeenCalledTimes(1);
  });

  it('opens the sheet when Inventário is picked inside the contract dialog', async () => {
    const wrapper = openWindow('contract', {
      closed: false,
      person: withDocs({ contract: { state: 'signed' } }),
    });
    await flushPromises();
    expect(openSheet).not.toHaveBeenCalled();
    wrapper.findComponent({ name: 'HubRoute' }).vm.$emit('select', 'inventory');
    await flushPromises();
    expect(openSheet).toHaveBeenCalledTimes(1);
  });
});

describe('HubDocWindow — message for the client', () => {
  const waiting = {
    state: 'sent',
    envelope_id: 'e1',
    deadline_at: '2026-12-25T10:00:00-03:00',
    signers: [{ role: 'customer', status: 'waiting', phone: '11988880000' }],
  };
  const person = docs => ({
    ...withDocs(docs),
    name: 'MARINA TESTE',
    phone_number: '+5511988880000',
  });

  it('puts the ready text in the message field and gets out of the way', async () => {
    const drafts = [];
    const listener = draft => drafts.push(draft);
    emitter.on(BUS_EVENTS.INSERT_CONVERSATION_AI_BRIEF_DRAFT, listener);
    const wrapper = openWindow('contract', {
      person: person({ contract: waiting }),
    });
    await flushPromises();
    await button(wrapper, 'Pôr no campo de mensagem').trigger('click');
    emitter.off(BUS_EVENTS.INSERT_CONVERSATION_AI_BRIEF_DRAFT, listener);

    expect(drafts).toHaveLength(1);
    expect(drafts[0].conversationId).toBe(501);
    expect(drafts[0].text).toContain('Olá, Marina!');
    expect(drafts[0].text).toContain('*25/12*');
    // The field may refuse it (a draft is there): only then it stays open.
    expect(hubDocWindow.minimized).toBe(false);
    drafts[0].onInserted();
    expect(hubDocWindow.minimized).toBe(true);
  });

  it('goes to the conversation first when another one is on screen', async () => {
    selectedChat = { id: 777 };
    const wrapper = openWindow('contract', {
      person: person({ contract: waiting }),
    });
    await flushPromises();
    expect(button(wrapper, 'Pôr no campo de mensagem')).toBeUndefined();
    await button(wrapper, 'Abrir a conversa').trigger('click');
    expect(push.mock.calls[0][0]).toContain('conversations/501');
  });

  it('has nothing to send once the client signed', async () => {
    const wrapper = openWindow('contract', {
      person: person({ contract: { ...waiting, state: 'signed' } }),
    });
    await flushPromises();
    expect(wrapper.text()).toContain('O cliente já assinou');
    expect(button(wrapper, 'Pôr no campo de mensagem')).toBeUndefined();
  });
});

describe('HubDocWindow — one window for everybody', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    RottaHubAPI.freightDriver.mockResolvedValue({
      data: { driver: null, files: 0 },
    });
  });

  it('looks the client up when the pop-up only knows the id', async () => {
    showContact.mockImplementation(() => {
      stored = {
        77: withDocs({ contract: { state: 'signed' } }),
      };
    });
    openWindow('contract', { person: null, contactId: 77 });
    await flushPromises();
    expect(showContact).toHaveBeenCalledTimes(1);
    expect(hubDocWindow.open).toBe(true);
  });

  it('keeps an inventory being filled instead of replacing it', async () => {
    openWindow('inventory', {
      person: withDocs({ contract: { state: 'signed' } }),
    });
    await flushPromises();
    expect(openSheet).toHaveBeenCalledTimes(1);

    sheetBusy = true;
    const other = withDocs({ contract: { state: 'signed' } });
    other.id = 88;
    other.custom_attributes.rotta_hub.freights[0].id = 'outro';
    openHubDoc({
      contact: other,
      freightId: 'outro',
      docKey: 'inventory',
      closed: true,
    });
    await flushPromises();
    expect(restoreSheet).toHaveBeenCalledTimes(1);
    expect(openSheet).toHaveBeenCalledTimes(1);
    const sheet = mounted.findComponent({ name: 'InventorySheet' });
    expect(sheet.props('contact').id).toBe(77);
  });
});
