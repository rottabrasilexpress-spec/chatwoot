import {
  dismissAllHubUpdates,
  dismissHubUpdate,
  hubUpdateState,
  hubUpdates,
  MAX_HUB_UPDATES,
  pushHubUpdate,
} from '../useRottaHubUpdates';

const event = (state, text = `Inventário ${state}`) => ({
  text,
  meta: { state, doc: 'inventory', freight_id: 'f1' },
});

describe('useRottaHubUpdates', () => {
  beforeEach(() => dismissAllHubUpdates());

  it('opens a pop-up with the client and every change', () => {
    pushHubUpdate({
      account_id: 1,
      contact_id: 6552,
      contact_name: ' Cristiane ',
      conversation_id: 99,
      hub_url: 'https://hub.example/',
      events: [
        event('partial', 'Inventário: motorista assinou, falta o cliente'),
      ],
    });
    expect(hubUpdates.value).toHaveLength(1);
    expect(hubUpdates.value[0]).toMatchObject({
      contactName: 'Cristiane',
      conversationId: 99,
      hubUrl: 'https://hub.example',
      state: 'partial',
    });
  });

  it('ignores pushes without changes', () => {
    pushHubUpdate({ contact_id: 1, events: [] });
    pushHubUpdate({ contact_id: 1, events: [{ text: '' }] });
    pushHubUpdate({ events: [event('signed')] });
    expect(hubUpdates.value).toHaveLength(0);
  });

  it('keeps one card per client, newest first, up to the limit', () => {
    for (let id = 1; id <= MAX_HUB_UPDATES + 2; id += 1)
      pushHubUpdate({ contact_id: id, events: [event('sent')] });
    pushHubUpdate({ contact_id: 3, events: [event('signed')] });
    expect(hubUpdates.value).toHaveLength(MAX_HUB_UPDATES);
    expect(hubUpdates.value[0]).toMatchObject({
      contactId: 3,
      state: 'signed',
    });
    expect(hubUpdates.value.filter(item => item.contactId === 3)).toHaveLength(
      1
    );
  });

  it('dismisses one card or all of them', () => {
    pushHubUpdate({ contact_id: 1, events: [event('sent')] });
    pushHubUpdate({ contact_id: 2, events: [event('sent')] });
    dismissHubUpdate(hubUpdates.value[0].key);
    expect(hubUpdates.value.map(item => item.contactId)).toEqual([1]);
    dismissAllHubUpdates();
    expect(hubUpdates.value).toEqual([]);
  });

  it('colors the card by the most important change', () => {
    expect(hubUpdateState([event('sent'), event('canceled')])).toBe('canceled');
    expect(hubUpdateState([event('signed'), event('refused')])).toBe('refused');
    expect(hubUpdateState([event('viewed')])).toBe('viewed');
    expect(hubUpdateState([{ text: 'x' }])).toBe('sent');
  });
});
