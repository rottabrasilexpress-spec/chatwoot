import { defineComponent, h, reactive, ref } from 'vue';
import { flushPromises, mount } from '@vue/test-utils';
import { emitter } from 'shared/helpers/mitt';
import { AI_PROGRESS_EVENT, useRottaAi } from '../useRottaAi';

const api = vi.hoisted(() => ({ get: vi.fn() }));
const state = vi.hoisted(() => ({ store: null }));
vi.mock('dashboard/api/captain/copilotThreads', () => ({ default: api }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => state.store,
}));

const question = (id, thread = 7) => ({
  id,
  message_type: 'user',
  message: { content: 'Qual o valor?' },
  created_at: Date.now() / 1000,
  thread,
});
const reply = (id, to, thread = 7) => ({
  id,
  message_type: 'assistant',
  message: { content: 'R$ 10', in_reply_to: to },
  created_at: Date.now() / 1000,
  thread,
});

describe('useRottaAi', () => {
  let records;
  let conversationId;
  let ai;
  let wrapper;
  let nextId;

  const open = async () => {
    wrapper = mount(
      defineComponent({
        setup() {
          ai = useRottaAi({ conversationId, enabled: ref(true) });
          return () => h('div');
        },
      })
    );
    await flushPromises();
  };

  beforeEach(() => {
    records = reactive([]);
    conversationId = ref(501);
    nextId = 100;
    api.get.mockResolvedValue({ data: { payload: [{ id: 7 }] } });
    state.store = {
      getters: {
        'copilotMessages/getMessagesByThreadId': id =>
          records.filter(record => record.thread === id),
      },
      dispatch: vi.fn(async (action, payload) => {
        if (action === 'copilotMessages/create') {
          nextId += 1;
          const record = question(nextId, payload.threadId);
          records.push(record);
          return record;
        }
        if (action === 'copilotThreads/create') {
          nextId += 1;
          records.push(question(nextId, 9));
          return { id: 9, copilot_message_id: nextId };
        }
        return records;
      }),
    };
  });
  afterEach(() => {
    wrapper?.unmount();
    vi.useRealTimers();
  });

  it('waits for the answer of the question it made', async () => {
    await open();
    await ai.ask({ text: ' Qual o valor? ', deep: true, voiceSeconds: 4 });

    expect(state.store.dispatch).toHaveBeenCalledWith(
      'copilotMessages/create',
      {
        threadId: 7,
        conversation_id: 501,
        message: 'Qual o valor?',
        mode: 'deep',
        voice_seconds: 4,
      }
    );
    expect(ai.pending.value).toBe(true);

    records.push(reply(200, 1));
    await flushPromises();
    expect(ai.pending.value).toBe(true);

    records.push(reply(201, 101));
    await flushPromises();
    expect(ai.pending.value).toBe(false);
  });

  it('starts the history of a client who was never asked about', async () => {
    api.get.mockResolvedValue({ data: { payload: [] } });
    await open();
    await ai.ask({ text: 'Resumo' });
    expect(state.store.dispatch).toHaveBeenCalledWith('copilotThreads/create', {
      request_type: 'conversation_ai',
      conversation_id: 501,
      message: 'Resumo',
    });
    expect(ai.messages.value).toHaveLength(1);
    expect(ai.pending.value).toBe(true);
  });

  it('gives the text back when the question could not be sent', async () => {
    await open();
    state.store.dispatch.mockRejectedValue(new Error('sem rede'));
    await expect(ai.ask({ text: 'Resumo' })).rejects.toThrow('sem rede');
    expect(ai.pending.value).toBe(false);
    expect(ai.outgoing.value).toBe(null);
  });

  it('never shows the history or the progress of another client', async () => {
    records.push(question(1), reply(2, 1));
    await open();
    expect(ai.messages.value).toHaveLength(2);
    await ai.ask({ text: 'Resumo' });
    emitter.emit(AI_PROGRESS_EVENT, {
      in_reply_to: 101,
      step: 'Escrevendo',
      text: 'O valor',
    });
    expect(ai.progress.value).toMatchObject({ text: 'O valor' });

    api.get.mockResolvedValue({ data: { payload: [] } });
    conversationId.value = 502;
    await flushPromises();
    expect(ai.messages.value).toEqual([]);
    expect(ai.pending.value).toBe(false);
    expect(ai.progress.value).toBe(null);
  });

  it('ignores a history that arrives after switching client', async () => {
    records.push(question(1));
    let finish;
    api.get.mockReturnValueOnce(
      new Promise(resolve => {
        finish = resolve;
      })
    );
    await open();
    api.get.mockResolvedValue({ data: { payload: [] } });
    conversationId.value = 502;
    await flushPromises();
    finish({ data: { payload: [{ id: 7 }] } });
    await flushPromises();
    expect(ai.messages.value).toEqual([]);
  });

  it('asks the server when the socket is silent and says it is late', async () => {
    vi.useFakeTimers();
    await open();
    await ai.ask({ text: 'Resumo' });
    state.store.dispatch.mockClear();
    await vi.advanceTimersByTimeAsync(11000);
    expect(state.store.dispatch).toHaveBeenCalledWith('copilotMessages/get', {
      threadId: 7,
      afterId: 101,
    });
    await vi.advanceTimersByTimeAsync(180000);
    expect(ai.request.value.late).toBe(true);
    ai.stopWaiting();
    expect(ai.pending.value).toBe(false);
  });
});
