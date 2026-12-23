import { createStore } from 'vuex';
import types from 'dashboard/store/mutation-types';
import conversationAiStatus, {
  conversationAiStatusPlugin,
  turnsAiOn,
} from 'dashboard/store/modules/conversationAiStatus';
import ConversationApi from 'dashboard/api/conversations';
import { emitter } from 'shared/helpers/mitt';

vi.mock('dashboard/api/conversations', () => ({
  default: { getAiStatuses: vi.fn(), setAiPause: vi.fn() },
}));

// The agent types "att, Rotta" to turn the assistant on: the switch moves in
// the same instant and the automation confirms it in the background.
describe('conversationAiStatus typed command', () => {
  let toasts;
  let closeChat;
  let nextId = 700;
  const collect = toast => toasts.push(toast);

  beforeEach(() => {
    vi.useFakeTimers();
    vi.resetAllMocks();
    toasts = [];
    emitter.on('newToastMessage', collect);
  });
  afterEach(async () => {
    closeChat?.();
    closeChat = null;
    emitter.off('newToastMessage', collect);
    await vi.advanceTimersByTimeAsync(60000);
    vi.clearAllTimers();
    vi.useRealTimers();
  });

  const automationSays = (id, state) =>
    ConversationApi.getAiStatuses.mockResolvedValue({
      data: {
        statuses: [{ conversation_id: String(id), state, toggleable: true }],
      },
    });

  const open = async state => {
    nextId += 1;
    const id = nextId;
    const store = createStore({
      mutations: { [types.ADD_MESSAGE]: () => {} },
      getters: {
        getConversationById: () => () => ({
          meta: { sender: { name: 'Mariana' } },
        }),
      },
      modules: { conversationAiStatus },
      plugins: [conversationAiStatusPlugin],
    });
    automationSays(id, state);
    store.dispatch('conversationAiStatus/subscribe', id);
    store.dispatch('conversationAiStatus/ensure', id);
    await vi.advanceTimersByTimeAsync(50);
    const now = () => store.getters['conversationAiStatus/getStatus'](id).state;
    expect(now()).toBe(state);
    closeChat = () => store.dispatch('conversationAiStatus/unsubscribe', id);
    return {
      id,
      now,
      add: message =>
        store.commit(types.ADD_MESSAGE, {
          conversation_id: id,
          message_type: 1,
          created_at: Math.floor(Date.now() / 1000),
          ...message,
        }),
      click: desired =>
        store.dispatch('conversationAiStatus/setState', {
          conversationId: id,
          desired,
        }),
    };
  };

  const send = (content, extra = {}) => ({
    id: 'temp-1',
    echo_id: 'temp-1',
    status: 'progress',
    content,
    ...extra,
  });

  it('reads the command the way the automation does', () => {
    // As the team writes it: after a sentence, on the next line.
    expect(turnsAiOn('podemos seguir? \\\natt, rotta')).toBe(true);
    expect(turnsAiOn('vamos seguir?\nAtt, Rotta')).toBe(true);
    expect(turnsAiOn('Att, Rotta')).toBe(true);
    expect(turnsAiOn('att,\\\nrotta')).toBe(true);
    expect(turnsAiOn('ATT ROTA')).toBe(true);
    expect(turnsAiOn('att, rotta\n\nqualquer dúvida, me chame')).toBe(true);
    expect(turnsAiOn('Oi, tudo bem?')).toBe(false);
    expect(turnsAiOn('a rota sai amanhã')).toBe(false);
    expect(turnsAiOn('batt rotta')).toBe(false);
    expect(turnsAiOn(null)).toBe(false);
  });

  it('turns on at once when the command comes after a sentence', async () => {
    const chat = await open('blocked');
    chat.add(send('podemos seguir? \\\natt, rotta'));
    expect(chat.now()).toBe('active');
    // The automation is still behind for a while: the switch stays.
    await vi.advanceTimersByTimeAsync(20000);
    expect(chat.now()).toBe('active');
    automationSays(chat.id, 'active');
    await vi.advanceTimersByTimeAsync(40000);
    expect(chat.now()).toBe('active');
    expect(toasts).toEqual([]);
  });

  it('goes back and says why only when the automation never obeys', async () => {
    const chat = await open('blocked');
    chat.add(send('podemos seguir?\natt, rotta'));
    await vi.advanceTimersByTimeAsync(30000);
    expect(chat.now()).toBe('active');
    expect(toasts).toEqual([]);
    await vi.advanceTimersByTimeAsync(10000);
    expect(chat.now()).toBe('blocked');
    expect(toasts).toHaveLength(1);
    expect(toasts[0].message).toBe('CONVERSATION.AI_STATUS.NOT_TURNED_ON');
    expect(toasts[0].action).toMatchObject({
      usei18n: true,
      variant: 'danger',
      params: { name: 'Mariana' },
    });
    await vi.advanceTimersByTimeAsync(90000);
    expect(toasts).toHaveLength(1);
  });

  it('goes back when the automation cannot be reached at all', async () => {
    const chat = await open('blocked');
    ConversationApi.getAiStatuses.mockRejectedValue(new Error('offline'));
    chat.add(send('att, rotta'));
    await vi.advanceTimersByTimeAsync(30000);
    expect(chat.now()).toBe('active');
    await vi.advanceTimersByTimeAsync(40000);
    expect(chat.now()).toBe('blocked');
    expect(toasts.map(toast => toast.message)).toEqual([
      'CONVERSATION.AI_STATUS.NOT_CONFIRMED',
    ]);
  });

  it('goes back at once when the message itself was not sent', async () => {
    const chat = await open('blocked');
    chat.add(send('podemos seguir?\natt, rotta'));
    chat.add(send('podemos seguir?\natt, rotta', { status: 'failed' }));
    expect(chat.now()).toBe('blocked');
    expect(toasts.map(toast => toast.message)).toEqual([
      'CONVERSATION.AI_STATUS.MESSAGE_NOT_SENT',
    ]);
  });

  it('finds the failed message by the id the server gave it', async () => {
    const chat = await open('active');
    chat.add(send('Oi, tudo bem?'));
    expect(chat.now()).toBe('blocked');
    chat.add(send('Oi, tudo bem?', { id: 91, status: 'sent' }));
    chat.add({ id: 91, status: 'failed', content: 'Oi, tudo bem?' });
    expect(chat.now()).toBe('active');
  });

  it('a click made after the message wins over late news of that message', async () => {
    const chat = await open('blocked');
    const human = { uazapi_track_source: 'chatwoot-human' };
    chat.add(send('podemos seguir?\natt, rotta'));
    ConversationApi.setAiPause.mockResolvedValue({
      data: { state: 'blocked' },
    });
    await chat.click('blocked');
    expect(chat.now()).toBe('blocked');
    chat.add(
      send('podemos seguir?\natt, rotta', {
        id: 92,
        status: 'delivered',
        content_attributes: human,
      })
    );
    expect(chat.now()).toBe('blocked');
    chat.add({
      id: 92,
      status: 'read',
      content: 'podemos seguir?\natt, rotta',
      content_attributes: human,
    });
    expect(chat.now()).toBe('blocked');
  });

  it('follows a colleague and the phone, but never the assistant', async () => {
    const chat = await open('blocked');
    chat.add({
      id: 93,
      status: 'sent',
      content: 'vamos seguir?\natt, rotta',
      content_attributes: { uazapi_track_source: 'chatwoot-human' },
    });
    expect(chat.now()).toBe('active');
    chat.add({
      id: 94,
      status: 'delivered',
      content: 'Oi! Aqui é a Isabela.',
      content_attributes: {
        uazapi_from_me: true,
        uazapi_was_sent_by_api: true,
      },
    });
    expect(chat.now()).toBe('active');
    chat.add({
      id: 95,
      status: 'delivered',
      content: 'te ligo já',
      content_attributes: { uazapi_from_me: true },
    });
    expect(chat.now()).toBe('blocked');
  });

  it('ignores news of an old message', async () => {
    const chat = await open('active');
    chat.add({
      id: 96,
      status: 'read',
      content: 'te ligo já',
      created_at: Math.floor(Date.now() / 1000) - 600,
      content_attributes: { uazapi_track_source: 'chatwoot-human' },
    });
    expect(chat.now()).toBe('active');
  });
});
