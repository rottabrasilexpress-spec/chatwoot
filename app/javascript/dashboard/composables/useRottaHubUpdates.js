import { shallowRef } from 'vue';

// Pop-ups for signature changes pushed by RottaHub::TrailStore as
// rotta_hub.updated. They stay until dismissed: a signed or canceled document
// must not go unnoticed while the agent is in another conversation.
export const MAX_HUB_UPDATES = 4;
export const hubUpdates = shallowRef([]);

const STATE_PRIORITY = [
  'refused',
  'failed',
  'expired',
  'canceled',
  'signed',
  'paid',
];

// The seal of the card follows its most important change.
export const hubUpdateState = events => {
  const states = events.map(event => event?.meta?.state).filter(Boolean);
  return (
    STATE_PRIORITY.find(state => states.includes(state)) ||
    states[states.length - 1] ||
    'sent'
  );
};

export const pushHubUpdate = (data, now = Date.now()) => {
  const events = Array.isArray(data?.events)
    ? data.events.filter(event => event?.text)
    : [];
  if (!data?.contact_id || !events.length) return;

  const update = {
    key: `${data.contact_id}-${now}-${Math.random().toString(36).slice(2, 7)}`,
    accountId: data.account_id,
    contactId: data.contact_id,
    contactName: String(data.contact_name || '').trim(),
    conversationId: data.conversation_id || null,
    hubUrl: String(data.hub_url || '').replace(/\/+$/, ''),
    events,
    state: hubUpdateState(events),
  };
  // A newer change of the same client replaces the older card.
  hubUpdates.value = [
    update,
    ...hubUpdates.value.filter(item => item.contactId !== update.contactId),
  ].slice(0, MAX_HUB_UPDATES);
};

export const dismissHubUpdate = key => {
  hubUpdates.value = hubUpdates.value.filter(item => item.key !== key);
};

export const dismissAllHubUpdates = () => {
  hubUpdates.value = [];
};
