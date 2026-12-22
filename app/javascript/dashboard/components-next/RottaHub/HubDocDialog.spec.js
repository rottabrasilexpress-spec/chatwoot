import { flushPromises, mount } from '@vue/test-utils';
import HubDocDialog from './HubDocDialog.vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { useAlert } from 'dashboard/composables';

vi.mock('dashboard/api/rottaHub', () => ({
  default: {
    freightDriver: vi.fn(),
    unlinkFreightDriver: vi.fn(),
    remind: vi.fn(),
  },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const DialogStub = {
  name: 'Dialog',
  emits: ['confirm', 'close'],
  props: ['title', 'description', 'width'],
  methods: { open: vi.fn(), close: vi.fn() },
  template:
    '<form @submit.prevent="$emit(\'confirm\')"><slot /><slot name="footer" /></form>',
};

const openSheet = vi.fn();
const SheetStub = {
  name: 'InventorySheet',
  props: ['contact'],
  methods: { open: openSheet },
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

const mountDialog = (closed = true, person = contact) =>
  mount(HubDocDialog, {
    props: { contact: person, closed },
    global: { stubs: { Dialog: DialogStub, InventorySheet: SheetStub } },
  });

const button = (wrapper, label) =>
  wrapper.findAll('button').find(item => item.text().includes(label));

describe('HubDocDialog — driver of the freight', () => {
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
    const wrapper = mountDialog();
    wrapper.vm.open(FREIGHT, 'inventory');
    await flushPromises();
    expect(RottaHubAPI.freightDriver).toHaveBeenCalledWith(77, FREIGHT);
    expect(wrapper.text()).toContain('Dermir Souza');
    expect(wrapper.text()).toContain('ABC1D23 · Mercedes-Benz 915C');
  });

  it('asks before unlinking and unlinks only after the confirmation', async () => {
    const wrapper = mountDialog();
    wrapper.vm.open(FREIGHT, 'inventory');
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
    const wrapper = mountDialog();
    wrapper.vm.open(FREIGHT, 'inventory');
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
    const wrapper = mountDialog();
    wrapper.vm.open(FREIGHT, 'contract');
    await flushPromises();
    expect(RottaHubAPI.freightDriver).not.toHaveBeenCalled();

    const notClosed = mountDialog(
      false,
      withDocs({ contract: { state: 'expired' } })
    );
    notClosed.vm.open(FREIGHT, 'inventory');
    await flushPromises();
    expect(RottaHubAPI.freightDriver).not.toHaveBeenCalled();
  });
});

describe('HubDocDialog — inventory filled in the chat', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    DialogStub.methods.open = vi.fn();
    RottaHubAPI.freightDriver.mockResolvedValue({
      data: { driver: null, files: 0 },
    });
  });

  const openInventory = async (closed, docs) => {
    const wrapper = mountDialog(closed, withDocs(docs));
    wrapper.vm.open(FREIGHT, 'inventory');
    await flushPromises();
    return wrapper;
  };

  it('opens the sheet for a closed client (label)', async () => {
    await openInventory(true, {});
    expect(openSheet).toHaveBeenCalledTimes(1);
    expect(DialogStub.methods.open).not.toHaveBeenCalled();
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
      expect(DialogStub.methods.open).not.toHaveBeenCalled();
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
    expect(DialogStub.methods.open).toHaveBeenCalledTimes(1);
    expect(RottaHubAPI.freightDriver).toHaveBeenCalledWith(77, FREIGHT);
  });

  it('never leaves the agent without a way to fill it in the chat', async () => {
    const wrapper = await openInventory(false, {
      contract: { state: 'expired' },
    });
    expect(DialogStub.methods.open).toHaveBeenCalledTimes(1);
    await button(wrapper, 'ROTTA_HUB.INVENTORY.FILL_IN_CHAT').trigger('click');
    await flushPromises();
    expect(openSheet).toHaveBeenCalledTimes(1);
  });

  it('opens the sheet when Inventário is picked inside the contract dialog', async () => {
    const wrapper = mountDialog(
      false,
      withDocs({ contract: { state: 'signed' } })
    );
    wrapper.vm.open(FREIGHT, 'contract');
    await flushPromises();
    expect(openSheet).not.toHaveBeenCalled();
    wrapper.findComponent({ name: 'HubRoute' }).vm.$emit('select', 'inventory');
    await flushPromises();
    expect(openSheet).toHaveBeenCalledTimes(1);
  });
});
