import { mount } from '@vue/test-utils';
import InventoryContract from './InventoryContract.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, params) => [key.split('.').pop(), params?.n].join(' ').trim(),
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
  delivery_date: '2026-12-28',
  items: items(5),
  services: [
    { type: 'assembly_destination', quantity: 1, items: 'Guarda-roupa' },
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
  it('shows the route, the dates, the count of items and the services', () => {
    const text = render().text();
    ['Rua A, 236', 'Rua B, 281', '23/12', '28/12', 'ITEMS 5'].forEach(part =>
      expect(text).toContain(part)
    );
    expect(text).toContain('ASSEMBLY');
    expect(text).not.toContain('desconhecido');
    expect(text).toContain('SIGNED');
  });

  it('opens and closes the whole list, with the pieces of each service', async () => {
    const wrapper = render();
    expect(wrapper.findAll('li')).toHaveLength(0);
    const toggle = wrapper.find('button[aria-expanded]');
    await toggle.trigger('click');
    expect(toggle.attributes('aria-expanded')).toBe('true');
    expect(wrapper.findAll('li')).toHaveLength(5);
    expect(wrapper.text()).toContain('Guarda-roupa');
    await toggle.trigger('click');
    expect(wrapper.findAll('li')).toHaveLength(0);
  });

  it('keeps the dates of the trail and offers a retry when the hub fails', async () => {
    const wrapper = render({ contract: null });
    expect(wrapper.text()).toContain('20/12');
    expect(wrapper.text()).toContain('FAILED');
    await wrapper.find('button').trigger('click');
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
