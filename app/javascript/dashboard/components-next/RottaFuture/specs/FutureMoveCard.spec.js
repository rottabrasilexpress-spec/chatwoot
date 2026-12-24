import { flushPromises, mount } from '@vue/test-utils';
import FutureMoveCard from '../FutureMoveCard.vue';
import FutureMoveSheet from '../FutureMoveSheet.vue';
import rottaFollowUpAPI from 'dashboard/api/rottaFollowUp';
import {
  futureMoveSheet,
  openFutureMove,
} from 'dashboard/composables/useFutureMove';

const { alert } = vi.hoisted(() => ({ alert: vi.fn() }));
vi.mock('dashboard/composables', () => ({ useAlert: alert }));
vi.mock('dashboard/api/rottaFollowUp', () => ({
  default: { future: vi.fn() },
}));

const ROW = {
  conversation_id: 9,
  customer_name: 'Ana',
  date: '2099-03-01',
  precision: 'month',
  said: 'só em março',
  source: 'client',
  status: 'active',
  next_kind: 'touch',
  next_at: '2099-01-15T12:00:00Z',
  touch: 0,
};
const card = labels =>
  mount(FutureMoveCard, { props: { conversationId: 9, labels } });
const button = (wrapper, text) =>
  wrapper.findAll('button').find(item => item.text().includes(text));

describe('FutureMoveCard', () => {
  beforeEach(() => {
    vi.useFakeTimers({ toFake: ['Date', 'setTimeout', 'clearTimeout'] });
    rottaFollowUpAPI.future.mockReset();
    alert.mockReset();
    futureMoveSheet.open = false;
  });
  afterEach(() => vi.useRealTimers());

  it('stays out of the way without the label', async () => {
    const wrapper = card(['orcamento-feito']);
    await flushPromises();
    expect(wrapper.find('section').exists()).toBe(false);
    expect(rottaFollowUpAPI.future).not.toHaveBeenCalled();
  });

  it('shows the date, the reason and the next message', async () => {
    rottaFollowUpAPI.future.mockResolvedValue({ data: { rows: [ROW] } });
    const wrapper = card(['mudanca-futura']);
    await flushPromises();
    expect(wrapper.text()).toContain('Março de 2099');
    expect(wrapper.text()).toContain('O cliente disse “só em março”');
    expect(wrapper.text()).toContain('A próxima mensagem sai em 15/01');
  });

  it('only sends after a second click', async () => {
    rottaFollowUpAPI.future.mockResolvedValue({
      data: { rows: [ROW], row: ROW },
    });
    const wrapper = card(['mudanca-futura']);
    await flushPromises();
    await button(wrapper, 'Enviar agora').trigger('click');
    await button(wrapper, 'Enviar mesmo?').trigger('click');
    expect(rottaFollowUpAPI.future).not.toHaveBeenCalledWith('dispatch_now', {
      conversation_id: 9,
    });
    vi.advanceTimersByTime(500);
    await button(wrapper, 'Enviar mesmo?').trigger('click');
    await flushPromises();
    expect(rottaFollowUpAPI.future).toHaveBeenCalledWith('dispatch_now', {
      conversation_id: 9,
    });
  });

  it('says when the queue does not answer', async () => {
    rottaFollowUpAPI.future.mockRejectedValue(new Error('x'));
    const wrapper = card(['mudanca-futura']);
    await flushPromises();
    expect(wrapper.text()).toContain('Não consegui ler a fila agora.');
  });
});

describe('FutureMoveSheet', () => {
  beforeEach(() => {
    HTMLDialogElement.prototype.showModal = vi.fn();
    rottaFollowUpAPI.future.mockReset();
  });
  const sheet = () =>
    mount(FutureMoveSheet, { global: { stubs: { teleport: true } } });

  it('opens with the date of the profile and saves the month chosen', async () => {
    rottaFollowUpAPI.future.mockResolvedValue({ data: { row: ROW } });
    openFutureMove({ conversationId: 9, name: 'Ana', suggestion: 'x' });
    const wrapper = sheet();
    const save = () => wrapper.find('button[type="submit"]');
    expect(save().attributes('disabled')).toBeDefined();
    const months = wrapper.findAll('.fms__months button');
    expect(months).toHaveLength(12);
    await months[4].trigger('click');
    expect(wrapper.find('.fms__plan').text()).toContain('ofereço atualizar');
    await wrapper.find('form').trigger('submit');
    await flushPromises();
    const [act, payload] = rottaFollowUpAPI.future.mock.calls[0];
    expect(act).toBe('set');
    expect(payload).toMatchObject({ conversation_id: 9, precision: 'month' });
    expect(payload.date).toMatch(/-01$/);
    expect(futureMoveSheet.open).toBe(false);
  });

  it('keeps the window open and shows why it did not save', async () => {
    rottaFollowUpAPI.future.mockRejectedValue({
      response: { data: { error: 'Essa data já passou.' } },
    });
    const date = `${new Date().getFullYear() + 1}-10-01`;
    openFutureMove({ conversationId: 9, name: 'Ana', row: { ...ROW, date } });
    const wrapper = sheet();
    await wrapper.find('form').trigger('submit');
    await flushPromises();
    expect(wrapper.find('[role="alert"]').text()).toBe('Essa data já passou.');
    expect(futureMoveSheet.open).toBe(true);
  });
});
