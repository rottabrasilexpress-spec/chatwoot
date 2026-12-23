import { flushPromises, mount } from '@vue/test-utils';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { groupOverview } from 'dashboard/helper/rottaPayments';
import PaymentOverview from './PaymentOverview.vue';

vi.mock('dashboard/api/rottaHub', () => ({
  default: { paymentsOverview: vi.fn() },
}));
vi.mock('dashboard/helper/rottaPayments', async importOriginal => ({
  ...(await importOriginal()),
  groupOverview: vi.fn(),
}));

const group = (key, title, amount, remaining) => ({
  key,
  title,
  amount,
  rows: [{ contact: { id: key, name: title }, view: { remaining } }],
});
const text = async groups => {
  RottaHubAPI.paymentsOverview.mockResolvedValue({ data: { items: [] } });
  groupOverview.mockReturnValue(groups);
  const wrapper = mount(PaymentOverview, {
    global: { stubs: { Avatar: true, PaymentMeter: true } },
  });
  await flushPromises();
  return wrapper
    .get('.fin-all__head')
    .text()
    .replace(/\u00a0/g, ' ');
};

describe('PaymentOverview', () => {
  it('says why the groups do not add up to the total', async () => {
    const head = await text([
      group('today', 'Vencem hoje', 640, 3200),
      group('waiting', 'Próximos', 2530, 2530),
    ]);
    expect(head).toContain('R$ 5.730,00');
    expect(head).toContain(
      'R$ 3.170,00 nas parcelas abaixo. O restante vence depois.'
    );
  });

  it('stays quiet when they do', async () => {
    const head = await text([group('waiting', 'Próximos', 2530, 2530)]);
    expect(head).not.toContain('parcelas abaixo');
  });
});
