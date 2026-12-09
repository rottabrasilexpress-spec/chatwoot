import { mount } from '@vue/test-utils';
import { nextTick } from 'vue';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import HubUpdateToasts from './HubUpdateToasts.vue';
import {
  dismissAllHubUpdates,
  hubUpdates,
  pushHubUpdate,
} from 'dashboard/composables/useRottaHubUpdates';

const push = vi.fn();
const openHub = vi.fn();

vi.mock('vue-router', () => ({ useRouter: () => ({ push }) }));
vi.mock('dashboard/helper/rottaHubTrail', async importOriginal => ({
  ...(await importOriginal()),
  openHub: url => openHub(url),
}));

const cristiane = {
  account_id: 1,
  contact_id: 6552,
  contact_name: 'Cristiane Moreira da Silva',
  conversation_id: 812,
  hub_url: 'https://hub.example',
  events: [
    {
      text: 'Inventário: motorista assinou, falta o cliente',
      meta: { state: 'partial', doc: 'inventory', freight_id: 'c3a59a6e' },
    },
  ],
};

describe('HubUpdateToasts', () => {
  const mountToasts = () =>
    mount(HubUpdateToasts, {
      global: {
        stubs: { Teleport: true, HubSeal: true, Icon: true },
        mocks: { $t: key => key },
      },
    });

  beforeEach(() => {
    dismissAllHubUpdates();
    push.mockClear();
    openHub.mockClear();
  });

  it('shows nothing until a change arrives, then the client and the change', async () => {
    const wrapper = mountToasts();
    expect(wrapper.find('li').exists()).toBe(false);
    pushHubUpdate(cristiane);
    await nextTick();
    expect(wrapper.text()).toContain('Cristiane Moreira da Silva');
    expect(wrapper.text()).toContain(
      'Inventário: motorista assinou, falta o cliente'
    );
  });

  it('opens the conversation and closes the card', async () => {
    pushHubUpdate(cristiane);
    const wrapper = mountToasts();
    await wrapper
      .findAll('button')
      .find(b => b.text() === 'ROTTA_HUB.UPDATES.OPEN_CHAT')
      .trigger('click');
    expect(push).toHaveBeenCalledWith('/app/accounts/1/conversations/812');
    expect(hubUpdates.value).toEqual([]);
  });

  it('opens the inventory of that freight in the hub', async () => {
    pushHubUpdate(cristiane);
    const wrapper = mountToasts();
    await wrapper
      .findAll('button')
      .find(b => b.text() === 'ROTTA_HUB.UPDATES.OPEN_HUB')
      .trigger('click');
    expect(openHub).toHaveBeenCalledWith(
      'https://hub.example/?tab=inventario&freight=c3a59a6e'
    );
  });

  it('closes a card with the X', async () => {
    pushHubUpdate(cristiane);
    const wrapper = mountToasts();
    await wrapper
      .find('button[aria-label="ROTTA_HUB.UPDATES.CLOSE"]')
      .trigger('click');
    expect(hubUpdates.value).toEqual([]);
  });
});
