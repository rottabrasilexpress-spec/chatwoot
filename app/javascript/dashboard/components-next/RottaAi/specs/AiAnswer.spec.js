import { flushPromises, shallowMount } from '@vue/test-utils';
import AiAnswer from '../AiAnswer.vue';

const ai = vi.hoisted(() => ({
  decide: vi.fn(),
  rate: vi.fn(),
  textUsed: vi.fn(),
}));
const hub = vi.hoisted(() => ({
  divergenceCheck: vi.fn(),
  divergenceOverride: vi.fn(),
}));
const store = vi.hoisted(() => ({ dispatch: vi.fn() }));
const lock = vi.hoisted(() => ({ open: vi.fn() }));
vi.mock('dashboard/api/rottaAi', () => ({ default: ai }));
vi.mock('dashboard/api/rottaHub', () => ({ default: hub }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({ useStore: () => store }));

const TEXT = 'Oi, Marina! A coleta ficou para o dia 20 de janeiro.';
const action = (id, type, params = {}) => ({
  id,
  type,
  title: type,
  state: 'pending',
  params,
});
const mountAnswer = actions =>
  shallowMount(AiAnswer, {
    props: {
      conversationId: 501,
      record: {
        id: 90,
        created_at: 1,
        message: { content: 'Preparei.', actions },
      },
    },
    global: {
      directives: { dompurifyHtml: {} },
      stubs: {
        RottaDivergenceAlert: {
          name: 'RottaDivergenceAlert',
          template: '<i />',
          methods: { open: lock.open },
        },
      },
    },
  });
const cards = wrapper => wrapper.findAllComponents({ name: 'AiActionCard' });

describe('AiAnswer', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    ai.decide.mockImplementation(async ({ actionId, decision }) => ({
      data: {
        id: 90,
        message: {
          actions: [
            {
              id: actionId,
              state: decision === 'approve' ? 'done' : 'rejected',
            },
          ],
        },
      },
    }));
    hub.divergenceCheck.mockResolvedValue({ data: { divergences: [] } });
    hub.divergenceOverride.mockResolvedValue({});
  });

  it('does nothing until the agent approves', async () => {
    const wrapper = mountAnswer([action('a1', 'nota', { text: 'Nota' })]);
    await flushPromises();
    expect(ai.decide).not.toHaveBeenCalled();

    cards(wrapper)[0].vm.$emit('reject');
    await flushPromises();
    expect(ai.decide).toHaveBeenCalledWith(
      expect.objectContaining({ actionId: 'a1', decision: 'reject' })
    );
  });

  it('sends the text the agent corrected, once, after the lock', async () => {
    const wrapper = mountAnswer([action('a1', 'mensagem', { text: 'Antigo' })]);
    cards(wrapper)[0].vm.$emit('approve', TEXT);
    cards(wrapper)[0].vm.$emit('approve', TEXT);
    await flushPromises();
    expect(hub.divergenceCheck).toHaveBeenCalledWith(501, TEXT);
    expect(ai.decide).toHaveBeenCalledTimes(1);
    expect(ai.decide).toHaveBeenCalledWith(
      expect.objectContaining({ decision: 'approve', text: TEXT })
    );
  });

  it('keeps a message that contradicts the conversation unless the agent insists', async () => {
    const divergences = [{ topic: 'Data' }];
    hub.divergenceCheck.mockResolvedValue({ data: { divergences } });
    lock.open.mockResolvedValueOnce('fix');
    const wrapper = mountAnswer([action('a1', 'mensagem', { text: TEXT })]);
    cards(wrapper)[0].vm.$emit('approve', TEXT);
    await flushPromises();
    expect(ai.decide).not.toHaveBeenCalled();

    lock.open.mockResolvedValueOnce('send');
    cards(wrapper)[0].vm.$emit('approve', TEXT);
    await flushPromises();
    expect(hub.divergenceOverride).toHaveBeenCalledWith(501, divergences);
    expect(ai.decide).toHaveBeenCalledTimes(1);
  });

  it('approves in order and stops at the first that fails', async () => {
    ai.decide
      .mockResolvedValueOnce({
        data: { id: 90, message: { actions: [{ id: 'a1', state: 'done' }] } },
      })
      .mockResolvedValueOnce({
        data: { id: 90, message: { actions: [{ id: 'a2', state: 'failed' }] } },
      });
    const wrapper = mountAnswer([
      action('a1', 'nota', { text: 'x' }),
      action('a2', 'fixar'),
      action('a3', 'status'),
    ]);
    await wrapper.get('.ai-answer__all').trigger('click');
    await flushPromises();
    expect(ai.decide.mock.calls.map(([call]) => call.actionId)).toEqual([
      'a1',
      'a2',
    ]);
  });
});
