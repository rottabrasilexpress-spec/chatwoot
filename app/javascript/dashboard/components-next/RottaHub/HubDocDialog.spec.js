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

const mountDialog = (closed = true) =>
  mount(HubDocDialog, {
    props: { contact, closed },
    global: { stubs: { Dialog: DialogStub, InventorySheet: true } },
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

  it('does not show the driver on the contract or for a client not closed', async () => {
    const wrapper = mountDialog();
    wrapper.vm.open(FREIGHT, 'contract');
    await flushPromises();
    expect(RottaHubAPI.freightDriver).not.toHaveBeenCalled();

    const notClosed = mountDialog(false);
    notClosed.vm.open(FREIGHT, 'inventory');
    await flushPromises();
    expect(RottaHubAPI.freightDriver).not.toHaveBeenCalled();
  });
});
