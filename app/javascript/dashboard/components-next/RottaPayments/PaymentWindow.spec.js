import { flushPromises, mount } from '@vue/test-utils';
import { reactive } from 'vue';
import { createStore } from 'vuex';
import PaymentWindow from './PaymentWindow.vue';
import { closePayments, openPayments } from 'dashboard/helper/rottaPayments';

vi.mock('dashboard/api/rottaHub', () => ({
  default: { payments: vi.fn(() => Promise.resolve({ data: {} })) },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-router', () => ({ useRouter: () => ({ push: vi.fn() }) }));

const client = {
  id: 77,
  name: 'Maria Teste',
  custom_attributes: {
    rotta_hub: {
      linked: true,
      freights: [
        {
          id: 'f1',
          code: 'RBX-1',
          docs: { contract: { state: 'signed' } },
          collection_date: '2026-12-16',
          delivery_date: '2026-12-20',
          payments: {
            total: 1000,
            stages: [
              { key: 'sinal', amount: 200, paid: true },
              { key: 'coleta', amount: 400, paid: false },
              { key: 'entrega', amount: 400, paid: false },
            ],
          },
        },
      ],
    },
  },
};

let people;
let show;
let mounted;
const open = async (answer = client) => {
  people = reactive({});
  show = vi.fn(async (_, { id }) => {
    await flushPromises();
    if (answer instanceof Error) throw answer;
    people[id] = answer;
  });
  openPayments({ contactId: 77, conversationId: 501, freightId: 'f1' });
  mounted = mount(PaymentWindow, {
    global: {
      plugins: [
        createStore({
          getters: {
            'contacts/getContact': () => id => people[id] || {},
            getSelectedChat: () => ({ id: 501 }),
            getCurrentAccountId: () => 1,
          },
          actions: { 'contacts/show': show },
        }),
      ],
      stubs: {
        teleport: true,
        transition: false,
        Avatar: true,
        PaymentMeter: true,
        PaymentTimeline: true,
        PaymentMessages: true,
        PaymentCosts: true,
        PaymentOverview: true,
      },
    },
  });
};

describe('PaymentWindow', () => {
  afterEach(() => {
    mounted?.unmount();
    closePayments();
  });

  it('loads a client that no screen had opened yet, as from the calendar', async () => {
    await open();
    expect(mounted.text()).toContain('Carregando os pagamentos');
    await flushPromises();
    await flushPromises();
    expect(show).toHaveBeenCalledWith(expect.anything(), { id: 77 });
    expect(mounted.text()).toContain('Maria Teste');
    expect(mounted.text()).toContain('Falta receber');
  });

  it('says when the client has nothing on the hub yet', async () => {
    await open({ id: 77, name: 'João Teste', custom_attributes: {} });
    await flushPromises();
    await flushPromises();
    expect(mounted.text()).toContain(
      'João Teste ainda não tem pagamentos no hub'
    );
  });

  it('lets the person try again when it could not load', async () => {
    await open(new Error('rede'));
    await flushPromises();
    await flushPromises();
    expect(mounted.text()).toContain('Não deu para carregar os pagamentos');
    await mounted.find('.fin-window__empty button').trigger('click');
    expect(show).toHaveBeenCalledTimes(2);
  });
});
