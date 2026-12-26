import ActionCableConnector from '../actionCable';
import { emitter } from 'shared/helpers/mitt';

vi.mock('shared/helpers/mitt', () => ({ emitter: { emit: vi.fn() } }));
vi.mock('../CaioAttentionAlertAudio', () => ({ default: { play: vi.fn() } }));
vi.mock('dashboard/composables/useImpersonation', () => ({
  useImpersonation: () => ({ isImpersonating: { value: false } }),
}));

global.chatwootConfig = { websocketURL: 'wss://test.chatwoot.com' };

const setHidden = hidden => {
  Object.defineProperty(document, 'hidden', {
    configurable: true,
    get: () => hidden,
  });
  document.dispatchEvent(new Event('visibilitychange'));
};
const reads = () =>
  emitter.emit.mock.calls.filter(
    ([name]) => name === 'fetch_conversation_stats'
  ).length;

describe('ActionCableConnector - requests per event', () => {
  let cable;
  let dispatch;
  const updated = labels =>
    cable.onReceived({
      event: 'conversation.updated',
      data: {
        id: 7,
        account_id: 1,
        labels,
        previous_changes: { label_list: [[], labels] },
      },
    });
  const catalogReads = () =>
    dispatch.mock.calls.filter(([name]) => name === 'labels/get').length;

  beforeEach(() => {
    vi.useFakeTimers();
    vi.clearAllMocks();
    dispatch = vi.fn();
    cable = ActionCableConnector.init(
      {
        dispatch,
        commit: vi.fn(),
        getters: {
          getCurrentAccountId: 1,
          'accounts/isFeatureEnabledonAccount': vi.fn(() => true),
          'labels/getLabels': [{ id: 1, title: 'kelvin' }],
        },
      },
      'test-token'
    );
  });

  afterEach(() => {
    setHidden(false);
    delete document.hidden;
    vi.clearAllTimers();
    vi.useRealTimers();
  });

  it('reads the counts once for a burst, 400 ms after it began', () => {
    cable.fetchConversationStats();
    vi.advanceTimersByTime(200);
    cable.fetchConversationStats();
    cable.fetchConversationStats();
    expect(reads()).toBe(0);
    vi.advanceTimersByTime(200);
    expect(reads()).toBe(1);

    cable.fetchConversationStats();
    vi.advanceTimersByTime(400);
    expect(reads()).toBe(2);
  });

  it('holds the read while the tab is hidden and does it on return', () => {
    setHidden(true);
    cable.fetchConversationStats();
    vi.advanceTimersByTime(400);
    cable.fetchConversationStats();
    vi.advanceTimersByTime(400);
    expect(reads()).toBe(0);
    setHidden(false);
    expect(reads()).toBe(1);
  });

  it('does not read the catalog again for a label it already has', () => {
    updated(['kelvin']);
    vi.advanceTimersByTime(1000);
    expect(catalogReads()).toBe(0);
    expect(reads()).toBe(1);
  });

  it('still reads the catalog for a label it does not know', () => {
    updated(['kelvin', 'nova']);
    vi.advanceTimersByTime(1000);
    expect(catalogReads()).toBe(2);
  });
});
