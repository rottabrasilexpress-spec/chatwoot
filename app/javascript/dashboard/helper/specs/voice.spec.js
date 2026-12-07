import { setActivePinia, createPinia } from 'pinia';
import { useCallsStore } from 'dashboard/stores/calls';
import {
  handleVoiceCallCreated,
  handleVoiceCallUpdated,
} from 'dashboard/helper/voice';

vi.mock('dashboard/api/channel/voice/twilioVoiceClient', () => ({
  default: { endClientCall: vi.fn() },
}));
vi.mock('dashboard/composables/useWhatsappCallSession', () => ({
  cleanupWhatsappSession: vi.fn(),
}));

let seq = 0;
const uazapiMessage = (status, overrides = {}) => ({
  content_type: 'voice_call',
  message_type: 0,
  conversation_id: 7,
  inbox_id: 3,
  conversation: { assignee_id: null },
  sender: { id: 99, name: 'Cliente', phone_number: '+5511999999999' },
  call: {
    id: 1,
    provider_call_id: `uazapi-${seq}`,
    provider: 'whatsapp',
    direction: 'incoming',
    status,
    answer_on_phone: true,
    ...overrides,
  },
});

describe('voice helper — calls answered on the Rotta phone', () => {
  let store;
  const commit = vi.fn();

  beforeEach(() => {
    setActivePinia(createPinia());
    store = useCallsStore();
    commit.mockClear();
    seq += 1;
  });

  it('rings an incoming Uazapi call flagged answerOnPhone', () => {
    handleVoiceCallCreated(uazapiMessage('ringing'), 1, 'online');

    expect(store.calls).toHaveLength(1);
    expect(store.calls[0].answerOnPhone).toBe(true);
    expect(store.calls[0].isActive).toBe(false);
  });

  it('stops ringing as soon as the call is answered on the phone', () => {
    handleVoiceCallCreated(uazapiMessage('ringing'), 1, 'online');
    handleVoiceCallUpdated(commit, uazapiMessage('in-progress'), 1, 'online');

    expect(store.calls).toHaveLength(0);
    // A late ringing snapshot must not bring the card back.
    handleVoiceCallCreated(uazapiMessage('ringing'), 1, 'online');
    expect(store.calls).toHaveLength(0);
  });

  it('never shows a card for a call placed from the Rotta phone', () => {
    handleVoiceCallCreated(
      uazapiMessage('ringing', { direction: 'outgoing' }),
      1,
      'online'
    );

    expect(store.calls).toHaveLength(0);
  });

  it('keeps regular WhatsApp calls answerable in the browser', () => {
    handleVoiceCallCreated(
      uazapiMessage('ringing', { answer_on_phone: false }),
      1,
      'online'
    );
    handleVoiceCallUpdated(
      commit,
      uazapiMessage('in-progress', { answer_on_phone: false }),
      1,
      'online'
    );

    expect(store.calls).toHaveLength(1);
    expect(store.calls[0].answerOnPhone).toBe(false);
  });
});
