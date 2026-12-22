import { flushPromises, mount } from '@vue/test-utils';
import { createStore } from 'vuex';
import ConversationAiAPI from 'dashboard/api/captain/conversationAi';
import MoveRouteBar from '../MoveRouteBar.vue';
import MoveRouteHoverCard from '../MoveRouteHoverCard.vue';
import MoveRouteLine from '../MoveRouteLine.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: key =>
      ({
        'ROTTA_PICKUP.COLLECTION_SHORT': 'Coleta',
        'ROTTA_PICKUP.DELIVERY_SHORT': 'Entrega',
        'ROTTA_PICKUP.PENDING': 'Pendente',
        'ROTTA_PICKUP.PLACE_PENDING': 'A definir',
        'ROTTA_PICKUP.EDIT_DATES': 'Alterar datas',
        'ROTTA_PICKUP.FILL_ROUTE': 'Preencher rota com IA',
      })[key] || key,
  }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/captain/conversationAi', () => ({
  default: { profile: vi.fn() },
}));

const contactWith = (origin, destination) => ({
  id: 7,
  custom_attributes: {
    other: 'kept',
    rotta_move_profile: { origin, destination },
  },
});
const contact = contactWith(
  'Rua das Flores, 10, João Pessoa (PB)',
  'São José (SC)'
);
const schedule = { starts_on: '2031-12-15' };

describe('MoveRouteHoverCard', () => {
  let anchor;
  let wrapper;
  const card = () => document.querySelector('[data-testid="move-route-card"]');
  const fire = (type, pointerType = 'mouse') => {
    const event = new Event(type);
    event.pointerType = pointerType;
    anchor.dispatchEvent(event);
  };
  const hover = async () => {
    fire('pointerenter');
    vi.advanceTimersByTime(200);
    await flushPromises();
  };

  beforeEach(() => {
    vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout', 'Date'] });
    anchor = document.createElement('div');
    document.body.appendChild(anchor);
    wrapper = mount(MoveRouteHoverCard, {
      props: { anchor, conversationId: 1, contact, schedule },
      global: {
        plugins: [
          createStore({
            modules: {
              accounts: { namespaced: true, getters: { isRTL: () => false } },
            },
          }),
        ],
      },
    });
  });

  afterEach(() => {
    wrapper.unmount();
    anchor.remove();
    vi.useRealTimers();
  });

  it('shows the pickup city in green and the delivery city in red', async () => {
    expect(card()).toBeNull();
    await hover();
    expect(card().querySelector('.text-n-teal-11').textContent.trim()).toBe(
      'João Pessoa\u00a0-\u00a0PB'
    );
    expect(card().querySelector('.text-n-ruby-11').textContent.trim()).toBe(
      'São José\u00a0-\u00a0SC'
    );
    expect(card().textContent).not.toContain('Flores');
  });

  it.each(['pointerleave', 'pointerdown', 'contextmenu'])(
    'disappears on %s',
    async type => {
      await hover();
      fire(type);
      await flushPromises();
      expect(card()).toBeNull();
    }
  );

  it('disappears when the list scrolls or the row is recycled', async () => {
    await hover();
    window.dispatchEvent(new Event('scroll'));
    await flushPromises();
    expect(card()).toBeNull();
    await hover();
    await wrapper.setProps({ conversationId: 2 });
    await flushPromises();
    expect(card()).toBeNull();
  });

  it('does not open when the mouse only crosses the row or on a tap', async () => {
    vi.advanceTimersByTime(1000);
    fire('pointerenter');
    vi.advanceTimersByTime(60);
    fire('pointerleave');
    fire('pointerenter', 'touch');
    vi.advanceTimersByTime(500);
    await flushPromises();
    expect(card()).toBeNull();
  });

  it('leaves nothing on screen when the row goes away', async () => {
    await hover();
    wrapper.unmount();
    expect(card()).toBeNull();
  });
});

describe('MoveRouteLine', () => {
  it('shows both cities and stays hidden without a route', () => {
    const line = mount(MoveRouteLine, { props: { contact } });
    expect(line.get('.text-n-teal-11').text()).toBe(
      'João Pessoa\u00a0-\u00a0PB'
    );
    expect(line.get('.text-n-ruby-11').text()).toBe('São José\u00a0-\u00a0SC');
    const empty = mount(MoveRouteLine, { props: { contact: { id: 1 } } });
    expect(empty.find('p').exists()).toBe(false);
  });
});

describe('MoveRouteBar', () => {
  const updateContact = vi.fn();
  const mountBar = value =>
    mount(MoveRouteBar, {
      props: { conversationId: 5138, contact: value, schedule },
      global: {
        plugins: [
          createStore({
            modules: {
              contacts: {
                namespaced: true,
                getters: { getContact: () => () => value },
                actions: {
                  updateContact: (_, payload) => updateContact(payload),
                },
              },
            },
          }),
        ],
      },
    });

  it('shows the route, the dates and opens the date editor', async () => {
    const bar = mountBar(contact);
    expect(bar.findAll('dt').map(item => item.text())).toEqual([
      'Coleta João Pessoa\u00a0-\u00a0PB',
      'Entrega São José\u00a0-\u00a0SC',
    ]);
    expect(bar.findAll('dd').map(item => item.text())).toEqual([
      '15/12/2031',
      'Pendente',
    ]);
    expect(bar.find('[aria-label="Preencher rota com IA"]').exists()).toBe(
      false
    );
    await bar.get('[aria-label="Alterar datas"]').trigger('click');
    expect(bar.emitted('editDates')).toHaveLength(1);
  });

  it('warns when the hub has another day and opens the date editor', async () => {
    const withHub = day => ({
      ...contact,
      custom_attributes: {
        ...contact.custom_attributes,
        rotta_hub: {
          linked: true,
          freights: [{ id: 'f1', status: 'active', collection_date: day }],
        },
      },
    });
    expect(
      mountBar(withHub('2031-12-15'))
        .find('[data-testid="hub-date-gap"]')
        .exists()
    ).toBe(false);
    const bar = mountBar(withHub('2031-12-18'));
    await bar.get('[data-testid="hub-date-gap"]').trigger('click');
    expect(bar.emitted('editDates')).toHaveLength(1);
    // Narrow screen: one button for the same action.
    await bar.setProps({ stacked: true });
    expect(bar.find('[aria-label="Alterar datas"]').exists()).toBe(false);
    expect(bar.find('[data-testid="hub-date-gap"]').exists()).toBe(true);
  });

  it('fills a missing route from the conversation and keeps other data', async () => {
    const profile = { origin: 'Penha/SC', destination: 'Uibaí/BA' };
    ConversationAiAPI.profile.mockResolvedValue({ data: { profile } });
    const bar = mountBar(contactWith('', ''));
    expect(bar.text()).toContain('Coleta');
    await bar.get('[aria-label="Preencher rota com IA"]').trigger('click');
    await flushPromises();
    expect(ConversationAiAPI.profile).toHaveBeenCalledWith(5138, {
      routeOnly: true,
    });
    expect(updateContact).toHaveBeenCalledWith(
      expect.objectContaining({
        id: 7,
        custom_attributes: { other: 'kept', rotta_move_profile: profile },
      })
    );
  });
});
