import { flushPromises, mount } from '@vue/test-utils';
import InventoryContract from './InventoryContract.vue';
import { inventoryItemIcon } from './inventoryItemIcon';

const alert = vi.fn();
vi.mock('dashboard/composables', () => ({ useAlert: text => alert(text) }));
vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    locale: { value: 'pt_BR' },
    t: (key, params) =>
      [key.split('.').pop(), params?.n, params?.day, params?.time]
        .filter(Boolean)
        .join(' '),
  }),
}));

const items = count =>
  Array.from({ length: count }, (_, index) => ({
    quantity: index + 1,
    name: `Item ${index + 1}`,
  }));
const contract = {
  origin: 'Rua A, 236',
  destination: 'Rua B, 281',
  collection_date: '2026-12-23',
  collection_time: '08:00',
  delivery_date: '2026-12-28',
  items: items(5),
  services: [
    { type: 'helper_origin', quantity: 2, items: '' },
    {
      type: 'assembly_destination',
      quantity: 1,
      items: '• Guarda-roupa\n• Cama',
    },
    { type: 'desconhecido', quantity: 1, items: 'x' },
  ],
};
const freight = {
  id: 'f1',
  collection_date: '2026-12-20',
  delivery_date: null,
  docs: { contract: { state: 'signed' } },
};
const render = props =>
  mount(InventoryContract, { props: { contract, freight, ...props } });

describe('InventoryContract', () => {
  it('tells pickup and delivery apart, each with its date, address and services', () => {
    const wrapper = render();
    const [origin, destination] = wrapper
      .findAll('.inv-contract-stop')
      .map(stop => stop.text());
    ['dez', '23', 'Quarta-feira 08:00', 'Rua A, 236', 'HELPERS 2'].forEach(
      part => expect(origin).toContain(part)
    );
    [
      '28',
      'Segunda-feira',
      'Rua B, 281',
      'ASSEMBLY',
      'Guarda-roupa, Cama',
    ].forEach(part => expect(destination).toContain(part));
    expect(origin).not.toContain('Rua B');
    expect(destination).not.toContain('HELPERS');
    expect(wrapper.text()).not.toContain('desconhecido');
    expect(wrapper.text()).toContain('ITEMS 5');
  });

  it('says when a place has no service, and when the furniture is not named', () => {
    const wrapper = render({
      contract: {
        ...contract,
        services: [{ type: 'disassembly_origin', quantity: 1, items: '' }],
      },
    });
    const [origin, destination] = wrapper.findAll('.inv-contract-stop');
    expect(origin.find('.is-warn').text()).toContain('NO_PIECES');
    expect(destination.text()).toContain('NONE_DESTINATION');
  });

  it('copies each address on its own', async () => {
    const writeText = vi.fn().mockResolvedValue();
    vi.stubGlobal('navigator', { clipboard: { writeText } });
    const wrapper = render();
    const [origin, destination] = wrapper.findAll('.inv-contract-copy');
    await destination.trigger('click');
    await flushPromises();
    expect(writeText).toHaveBeenLastCalledWith('Rua B, 281');
    expect(destination.classes()).toContain('is-done');
    expect(origin.classes()).not.toContain('is-done');
    await origin.trigger('click');
    await flushPromises();
    expect(writeText).toHaveBeenLastCalledWith('Rua A, 236');
    expect(origin.classes()).toContain('is-done');
    expect(destination.classes()).not.toContain('is-done');

    writeText.mockRejectedValueOnce(new Error('denied'));
    await origin.trigger('click');
    await flushPromises();
    expect(alert).toHaveBeenCalledWith('COPY_FAILED');
    vi.unstubAllGlobals();
  });

  it('opens and closes the whole list', async () => {
    const wrapper = render();
    expect(wrapper.findAll('.inv-contract-items li')).toHaveLength(0);
    const toggle = wrapper.find('button[aria-expanded]');
    await toggle.trigger('click');
    expect(toggle.attributes('aria-expanded')).toBe('true');
    expect(wrapper.findAll('.inv-contract-items li')).toHaveLength(5);
    await toggle.trigger('click');
    expect(wrapper.findAll('.inv-contract-items li')).toHaveLength(0);
  });

  it('keeps the dates of the trail and offers a retry when the hub fails', async () => {
    const wrapper = render({ contract: null });
    expect(wrapper.text()).toContain('20');
    expect(wrapper.text()).toContain('Domingo');
    expect(wrapper.text()).toContain('FAILED');
    expect(wrapper.text()).not.toContain('NONE_ORIGIN');
    await wrapper.find('.inv-contract-action').trigger('click');
    expect(wrapper.emitted('retry')).toHaveLength(1);
  });

  it('says the item list is empty instead of hiding it', () => {
    const wrapper = render({ contract: { ...contract, items: [] } });
    expect(wrapper.text()).toContain('NO_ITEMS');
  });

  it('follows the signature live and does not break without a freight', async () => {
    const wrapper = render({
      freight: { ...freight, docs: { contract: { state: 'sent' } } },
    });
    expect(wrapper.text()).toContain('WAITING');
    await wrapper.setProps({ freight });
    expect(wrapper.text()).toContain('SIGNED');
    await wrapper.setProps({ freight: {}, contract: null, loading: true });
    expect(wrapper.text()).toContain('LOADING');
  });
});

describe('inventoryItemIcon', () => {
  it.each([
    ['Caixas (4 de 50x70 com 2 abajures', 'i-lucide-package'],
    ['Mesa de jantar com 6 cadeiras', 'i-lucide-table-2'],
    ['Guarda-roupa 6 portas', 'i-lucide-shirt'],
    ['Cama box casal', 'i-lucide-bed-double'],
    ['Máquina de lavar 12kg', 'i-lucide-washing-machine'],
    ['Rack para TV', 'i-lucide-library'],
    ['Cômoda', 'i-lucide-rows-3'],
    ['Motor de portão', 'i-lucide-box'],
    ['', 'i-lucide-box'],
  ])('%s', (name, icon) => expect(inventoryItemIcon(name)).toBe(icon));
});
