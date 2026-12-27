import { flushPromises, mount } from '@vue/test-utils';
import InventorySheet from './InventorySheet.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
const api = vi.hoisted(() => ({
  freightDriver: vi.fn(),
  checkDriverWhatsapp: vi.fn(),
  unlinkFreightDriver: vi.fn(),
}));
vi.mock('dashboard/api/rottaHub', () => ({ default: api }));
vi.mock('./DriverGroupCard.vue', () => ({
  __esModule: true,
  __isTeleport: false,
  __isKeepAlive: false,
  default: {
    name: 'DriverGroupCard',
    props: ['contact', 'driverPhone', 'driverName', 'startOpen'],
    template: '<div class="group">{{ driverName }}|{{ driverPhone }}</div>',
  },
}));

const contact = { id: 9, name: 'Marina', phone_number: '+5511900001111' };
const DRIVER = { id: 'd1', name: 'JOAO TESTE', phone: '4891721470', trips: 1 };

const openSheet = async driver => {
  api.freightDriver.mockResolvedValue({ data: { driver, files: 3 } });
  const wrapper = mount(InventorySheet, {
    props: { contact },
    global: { stubs: { Teleport: true, InventoryContract: true } },
    attachTo: document.body,
  });
  wrapper.vm.open({ id: 'f1', docs: {} });
  await flushPromises();
  await vi.dynamicImportSettled();
  await flushPromises();
  return wrapper;
};
const group = wrapper => wrapper.find('.group').text();
const button = (wrapper, label) =>
  wrapper.findAll('button').find(item => item.text().includes(label));

describe('InventorySheet, the driver already on the freight', () => {
  beforeEach(() => {
    HTMLDialogElement.prototype.showModal = vi.fn();
    HTMLDialogElement.prototype.close = vi.fn();
    api.checkDriverWhatsapp.mockResolvedValue({ data: { status: 'found' } });
    api.unlinkFreightDriver.mockResolvedValue({ data: { ok: true } });
  });

  it('brings his number with his name', async () => {
    const wrapper = await openSheet(DRIVER);
    expect(wrapper.find('input[type="tel"]').element.value).toBe(
      '(48) 9172-1470'
    );
    expect(group(wrapper)).toBe('JOAO TESTE|(48) 9172-1470');
  });

  it('keeps what the person types', async () => {
    const wrapper = await openSheet(DRIVER);
    await wrapper.find('input[type="tel"]').setValue('11965920000');
    expect(group(wrapper)).toContain('(11) 96592-0000');
  });

  it('forgets his number when he leaves the freight', async () => {
    const wrapper = await openSheet(DRIVER);
    await button(wrapper, 'LINKED.UNLINK').trigger('click');
    await button(wrapper, 'LINKED.CONFIRM').trigger('click');
    await flushPromises();
    expect(wrapper.find('input[type="tel"]').element.value).toBe('');
    expect(group(wrapper)).toBe('|');
  });

  it('stays empty when nobody is on the freight', async () => {
    const wrapper = await openSheet(null);
    expect(group(wrapper)).toBe('|');
  });
});
