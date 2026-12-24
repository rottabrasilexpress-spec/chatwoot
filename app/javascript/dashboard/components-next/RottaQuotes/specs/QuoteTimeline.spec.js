import { flushPromises, mount } from '@vue/test-utils';
import { emitter } from 'shared/helpers/mitt';
import RottaHubAPI from 'dashboard/api/rottaHub';
import QuoteTimeline from '../QuoteTimeline.vue';

const push = vi.fn();
vi.mock('vue-router', () => ({ useRouter: () => ({ push }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ getters: { getCurrentAccountId: 1 } }),
}));
vi.mock('../QuotePdfWindow.vue', () => ({
  __esModule: true,
  default: {
    name: 'QuotePdfWindow',
    props: ['sheet', 'title'],
    emits: ['attach', 'close'],
    template: '<div />',
  },
}));
vi.mock('dashboard/api/rottaHub', () => ({
  default: { quoteHistory: vi.fn() },
}));

const quote = (code, value, extra = {}) => ({
  code,
  at: '2026-12-10T15:00:00Z',
  value,
  transport_only: value,
  items: [{ name: 'Sofá', quantity: 1 }],
  message_id: 77,
  conversation_id: 5,
  ...extra,
});
const quotes = [
  quote('C', 5600, { kind: 'material', previous_code: 'B' }),
  quote('B', 5000, { kind: 'material', previous_code: 'A' }),
  quote('A', 4000),
];
const open = async (props = {}, data = { quotes, pending: null }) => {
  RottaHubAPI.quoteHistory.mockResolvedValue({ data });
  const showConversation = vi.fn();
  const wrapper = mount(QuoteTimeline, {
    props: { contactId: 1, conversationId: 5, ...props },
    global: { provide: { rottaShowConversation: showConversation } },
  });
  await flushPromises();
  return { wrapper, showConversation };
};
const button = (wrapper, text) =>
  wrapper.findAll('button').find(item => item.text().startsWith(text));

describe('QuoteTimeline', () => {
  beforeEach(() => push.mockReset());

  it('stays out of the way of a client without quotes', async () => {
    const { wrapper } = await open({}, { quotes: [], pending: null });
    expect(wrapper.find('section').exists()).toBe(false);
  });

  it('shows the last two and the others on a click', async () => {
    const { wrapper } = await open();
    expect(wrapper.findAll('li.qt__row')).toHaveLength(2);
    await button(wrapper, 'Ver o orçamento anterior').trigger('click');
    expect(wrapper.findAll('li.qt__row')).toHaveLength(3);
  });

  it('fills an empty field at once', async () => {
    const { wrapper } = await open();
    await button(wrapper, 'Usar').trigger('click');
    expect(wrapper.emitted('use')).toEqual([['R$ 5.600,00']]);
  });

  it('asks before replacing the amount of the profile', async () => {
    const { wrapper } = await open({ amount: 'R$ 7.700,00' });
    expect(wrapper.find('.qt__chosen').text()).toContain(
      'não está em nenhum orçamento'
    );
    await button(wrapper, 'Usar').trigger('click');
    expect(wrapper.emitted('use')).toBeUndefined();
    expect(wrapper.find('[role="alertdialog"]').text()).toContain(
      'Trocar R$ 7.700,00 por'
    );
    await button(wrapper, 'Cancelar').trigger('click');
    expect(wrapper.emitted('use')).toBeUndefined();
    await button(wrapper, 'Usar').trigger('click');
    await button(wrapper, 'Trocar').trigger('click');
    expect(wrapper.emitted('use')).toEqual([['R$ 5.600,00']]);
  });

  it('marks the amount the profile already has', async () => {
    const { wrapper } = await open({ amount: 'R$ 5.600,00' });
    expect(wrapper.find('.qt__current').text()).toBe('No perfil');
  });

  it('puts the contracted amount first, large and never hidden', async () => {
    const { wrapper } = await open(
      { amount: 'R$ 3.400,00', contract: 3400 },
      {
        quotes: [
          ...quotes.slice(0, 2),
          quote('A', 4000, { transport_only: 3400 }),
        ],
        pending: null,
      }
    );
    expect(wrapper.find('.qt__chosen-title').text()).toBe('Valor contratado');
    expect(wrapper.find('.qt__chosen-money').text()).toBe('R$ 3.400,00');
    expect(wrapper.find('.qt__chosen').text()).toContain('sem os serviços');
    const rows = wrapper.findAll('li.qt__row');
    expect(rows).toHaveLength(3);
    expect(rows[2].classes()).toContain('is-chosen');
    expect(rows[2].find('.qt__money').text()).toBe('R$ 3.400,00');
    expect(wrapper.findAll('.qt__price.is-main')).toHaveLength(0);
    expect(wrapper.findAll('.qt__current')).toHaveLength(1);
    expect(wrapper.find('.qt__current').text()).toBe('Contratado');
  });

  it('remembers the contract before the profile is changed', async () => {
    const { wrapper } = await open({ amount: 'R$ 5.000,00', contract: 5000 });
    await button(wrapper, 'Usar').trigger('click');
    expect(wrapper.find('[role="alertdialog"]').text()).toContain(
      'O contrato assinado é de R$ 5.000,00'
    );
  });

  it('puts the PDF in the field of the open conversation', async () => {
    const { wrapper, showConversation } = await open({
      client: 'Marina Teste',
      origin: 'Santos - SP',
      destination: 'Vitória - ES',
    });
    await button(wrapper, 'PDF').trigger('click');
    await flushPromises();
    await vi.dynamicImportSettled();
    const sheet = wrapper.findComponent({ name: 'QuotePdfWindow' });
    expect(sheet.props('sheet').data.options[0].value).toBe(5600);

    const asked = [];
    const field = request => {
      asked.push([request.conversationId, request.file]);
      request.state = 'attached';
    };
    emitter.on('attachToReply', field);
    sheet.vm.$emit('attach', 'arquivo');
    await flushPromises();
    emitter.off('attachToReply', field);
    expect(asked).toEqual([[5, 'arquivo']]);
    expect(showConversation).toHaveBeenCalled();
    expect(wrapper.findComponent({ name: 'QuotePdfWindow' }).exists()).toBe(
      false
    );
  });

  it('never calls the contracted quote expired', async () => {
    const { wrapper } = await open({
      contract: 4000,
      client: 'Marina Teste',
      origin: 'Santos/SP',
      destination: 'Vitória/ES',
    });
    const expiredOf = async amount => {
      const row = wrapper
        .findAll('li.qt__row')
        .find(item => item.text().includes(amount));
      await button(row, 'PDF').trigger('click');
      await vi.dynamicImportSettled();
      await flushPromises();
      return wrapper.findComponent({ name: 'QuotePdfWindow' }).props('sheet')
        .expiredAt;
    };
    expect(await expiredOf('4.000,00')).toBeNull();
    expect(await expiredOf('5.600,00')).toBeInstanceOf(Date);
  });

  it('goes to the message and gets the window out of the way', async () => {
    const seen = vi.fn();
    emitter.on('SCROLL_TO_MESSAGE', seen);
    document.body.innerHTML = '<div id="message77"></div>';
    const { wrapper, showConversation } = await open();
    await button(wrapper, 'Ver na conversa').trigger('click');
    await flushPromises();
    expect(showConversation).toHaveBeenCalled();
    expect(seen).toHaveBeenCalledWith({ messageId: 77 });
    emitter.off('SCROLL_TO_MESSAGE', seen);
  });

  it('opens the other conversation on the message', async () => {
    const { wrapper } = await open({ conversationId: 9 });
    await button(wrapper, 'Ver na conversa').trigger('click');
    await flushPromises();
    expect(push).toHaveBeenCalledWith({
      path: '/app/accounts/1/conversations/5',
      query: { messageId: 77 },
    });
  });

  it('says it is waiting for approval without any amount', async () => {
    const { wrapper } = await open(
      {},
      { quotes: [], pending: { at: '2026-12-24T12:00:00Z', kind: 'discount' } }
    );
    expect(wrapper.text()).toContain('Pedido de desconto esperando aprovação');
    expect(wrapper.text()).not.toContain('R$');
  });
});
