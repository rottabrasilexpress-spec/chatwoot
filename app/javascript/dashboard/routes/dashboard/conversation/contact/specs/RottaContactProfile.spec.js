import { flushPromises, mount } from '@vue/test-utils';

import RottaContactProfile from '../RottaContactProfile.vue';
import ConversationAiAPI from 'dashboard/api/captain/conversationAi';
import RottaHubAPI from 'dashboard/api/rottaHub';
import {
  hasUnsavedProfile,
  pendingProfileDraft,
  takeProfileDraft,
} from 'dashboard/composables/useProfileDrafts';

const dispatch = vi.fn();

vi.mock('dashboard/composables/store', async () => {
  const { ref } = await import('vue');
  return {
    useStore: () => ({
      dispatch,
      getters: { getConversationById: () => null, getCurrentAccountId: 1 },
    }),
    useMapGetter: () => ref([]),
  };
});

vi.mock('dashboard/api/rottaHub', () => ({
  default: {
    quoteCubage: vi.fn(),
    quoteHistory: vi.fn().mockResolvedValue({ data: { quotes: [] } }),
  },
}));

vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRouter: () => ({ push: vi.fn() }),
}));

vi.mock(
  'dashboard/components/widgets/conversation/components/GalleryView.vue',
  () => ({ default: { template: '<div />' } })
);

vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
}));

vi.mock('dashboard/api/captain/conversationAi', () => ({
  default: {
    profile: vi.fn(),
  },
}));

vi.mock('dashboard/routes/dashboard/conversation/SharedFiles.vue', () => ({
  default: { template: '<div data-testid="shared-files" />' },
}));

const typedContact = (id, profile = {}, name = 'Maria 07/01/2027') => ({
  id,
  name,
  custom_attributes: {
    rotta_move_profile: { origin: 'Campinas - SP', ...profile },
  },
});
const valueInput = wrapper => wrapper.find('input[placeholder="R$ 0,00"]');
const originInput = wrapper =>
  wrapper.find('input[autocomplete="address-level2"]');

describe('RottaContactProfile edits', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    dispatch.mockReset();
    dispatch.mockResolvedValue();
  });
  afterEach(() => {
    [1, 2].forEach(takeProfileDraft);
    vi.useRealTimers();
  });

  it('saves only what was typed, over the latest profile', async () => {
    const wrapper = mount(RottaContactProfile, {
      props: { contact: typedContact(1) },
    });
    await valueInput(wrapper).setValue('R$ 7.700,00');
    // The AI writes the address while the form is open.
    await wrapper.setProps({
      contact: typedContact(1, { origin_address: 'Rua A, 10' }),
    });
    expect(valueInput(wrapper).element.value).toBe('R$ 7.700,00');
    expect(wrapper.find('#rotta-origin-address').element.value).toBe(
      'Rua A, 10'
    );
    await wrapper.find('form').trigger('submit');

    expect(dispatch).toHaveBeenCalledWith('contacts/update', {
      id: 1,
      customAttributes: {
        rotta_move_profile: {
          origin: 'Campinas - SP',
          origin_address: 'Rua A, 10',
          budget_value: 'R$ 7.700,00',
        },
        rotta_profile_typed_now: ['budget_value'],
      },
    });
    wrapper.unmount();
    vi.advanceTimersByTime(1000);
    expect(pendingProfileDraft.value).toBeNull();
  });

  it('asks before discarding when another client is opened', async () => {
    const wrapper = mount(RottaContactProfile, {
      props: { contact: typedContact(1) },
    });
    await originInput(wrapper).setValue('Santos - SP');
    await wrapper.setProps({ contact: typedContact(2, {}, 'João') });
    vi.advanceTimersByTime(1000);

    expect(pendingProfileDraft.value).toMatchObject({
      contactId: 1,
      name: 'Maria',
      changed: { origin: 'Santos - SP' },
    });
    // The client now on screen has their own data, with nothing unsaved.
    expect(originInput(wrapper).element.value).toBe('Campinas - SP');
    expect(wrapper.text()).toContain('Sincronizado com o contato');
    wrapper.unmount();
  });

  it('keeps the edits when the profile moves from the window to the side', async () => {
    const first = mount(RottaContactProfile, {
      props: { contact: typedContact(1) },
    });
    await originInput(first).setValue('Santos - SP');
    first.unmount();
    const second = mount(RottaContactProfile, {
      props: { contact: typedContact(1) },
    });
    vi.advanceTimersByTime(1000);

    expect(pendingProfileDraft.value).toBeNull();
    expect(originInput(second).element.value).toBe('Santos - SP');
    expect(second.text()).toContain('Alterações não salvas');
    originInput(second).setValue('Campinas - SP');
    second.unmount();
    vi.advanceTimersByTime(1000);
    // Typed back to what it was: nothing to ask.
    expect(pendingProfileDraft.value).toBeNull();
  });

  it('never carries what was typed into another transport of the client', async () => {
    const withMove = (id, profile) => {
      const client = typedContact(1, profile);
      client.custom_attributes.rotta_moves = { current: { freight_id: id } };
      return client;
    };
    const wrapper = mount(RottaContactProfile, {
      props: { contact: withMove('a', {}), conversationId: 10 },
    });
    await originInput(wrapper).setValue('Santos - SP');
    expect(hasUnsavedProfile(1)).toBe(true);

    await wrapper.setProps({ contact: withMove('b', { origin: '' }) });
    await flushPromises();

    expect(originInput(wrapper).element.value).toBe('');
    expect(hasUnsavedProfile(1)).toBe(false);
    wrapper.unmount();
    vi.advanceTimersByTime(1000);
    expect(pendingProfileDraft.value).toBe(null);
  });

  it('asks when the save fails after the person left', async () => {
    let fail;
    dispatch.mockReturnValue(
      new Promise((_, reject) => {
        fail = reject;
      })
    );
    const wrapper = mount(RottaContactProfile, {
      props: { contact: typedContact(1) },
    });
    await originInput(wrapper).setValue('Santos - SP');
    await wrapper.find('form').trigger('submit');
    await wrapper.setProps({ contact: typedContact(2, {}, 'João') });
    fail(new Error('offline'));
    await flushPromises();
    vi.advanceTimersByTime(1000);

    expect(pendingProfileDraft.value?.changed).toEqual({
      origin: 'Santos - SP',
    });
    wrapper.unmount();
  });

  it('opens a profile saved with empty or numeric values', () => {
    const wrapper = mount(RottaContactProfile, {
      props: {
        contact: typedContact(1, { origin: null, budget_value: 7700 }),
      },
    });
    expect(valueInput(wrapper).element.value).toBe('7700');
    wrapper.unmount();
  });
});

describe('RottaContactProfile', () => {
  beforeEach(() => {
    dispatch.mockReset();
    ConversationAiAPI.profile.mockReset();
  });

  it('restores operational fields from the contact without replacing attachments', () => {
    const wrapper = mount(RottaContactProfile, {
      props: {
        contact: {
          id: 1862,
          custom_attributes: {
            rotta_move_profile: {
              origin: 'Brasília',
              destination: 'Salvador-Bahia',
              move_date: 'Entre 20 e 30 dias',
              items: 'Relação de bens no DOCX anexado',
            },
          },
        },
      },
    });

    expect(wrapper.text()).toContain('Perfil da mudança');
    expect(
      wrapper.find('input[autocomplete="address-level2"]').element.value
    ).toBe('Brasília');
    expect(
      wrapper.findAll('input[autocomplete="address-level2"]')[1].element.value
    ).toBe('Salvador-Bahia');
    expect(
      wrapper.find('input[placeholder="Ex.: 25/10/2026"]').element.value
    ).toBe('Entre 20 e 30 dias');
    expect(wrapper.text()).not.toContain('Anexos');
  });

  it('shows the quote cubage, assembly as yes/no and grouped notes', async () => {
    RottaHubAPI.quoteCubage.mockResolvedValue({
      data: {
        found: true,
        code: 'RBX-TESTE',
        cubage: 23.4,
        vehicle: 'Caminhão 3/4',
        updated_at: '2026-12-18T12:00:00Z',
        item_cubage: [{ name: 'Guarda-roupa', quantity: 1, m3: 2.4 }],
      },
    });
    const wrapper = mount(RottaContactProfile, {
      props: {
        contact: {
          id: 7,
          custom_attributes: {
            rotta_move_profile: {
              budget_value: 'R$ 3.991,81',
              driver_value: 'R$ 1.800,00',
              disassembly_items:
                '• Guarda-roupa\n• Cama (pedido, ainda não orçado)',
              assembly_items: 'Não precisa',
              observations:
                'Pagamento: 20% sinal, 40% na carga. Referência da casa: muro azul.',
            },
          },
        },
      },
    });
    await flushPromises();

    expect(wrapper.text()).toContain('23,4 m³');
    expect(wrapper.text()).toContain('Caminhão 3/4');
    expect(wrapper.text()).toContain('Fica para a Rotta');
    expect(wrapper.text()).toContain('Guarda-roupa');
    expect(wrapper.text()).toContain('pedido, ainda não orçado');
    const radios = wrapper.findAll('[role="radio"]');
    expect(radios[0].attributes('aria-checked')).toBe('true');
    expect(radios[3].attributes('aria-checked')).toBe('true');
    expect(wrapper.text()).toContain('Pagamento');
    expect(wrapper.text()).toContain('Referência');
  });

  it('fills the profile through the isolated conversation AI action', async () => {
    ConversationAiAPI.profile.mockResolvedValue({
      data: {
        ok: true,
        profile: {
          origin: 'Brasília',
          destination: 'Salvador',
          move_date: '25/10/2026',
          budget_value: '',
          items: '',
          observations: '',
          helpers_origin: 0,
          helpers_destination: 0,
          assembly_items: '',
          disassembly_items: '',
        },
        changed_fields: ['origin', 'destination', 'move_date'],
      },
    });

    const wrapper = mount(RottaContactProfile, {
      props: {
        conversationId: 2165,
        contact: { id: 1862, custom_attributes: {} },
      },
    });

    await wrapper
      .find('button[aria-label="Preencher perfil da mudança com IA"]')
      .trigger('click');
    await flushPromises();

    expect(ConversationAiAPI.profile).toHaveBeenCalledWith(2165);
    expect(
      wrapper.find('input[autocomplete="address-level2"]').element.value
    ).toBe('Brasília');
    expect(
      wrapper.findAll('input[autocomplete="address-level2"]')[1].element.value
    ).toBe('Salvador');
  });

  it('changes a service only after the answer, and saves only it', async () => {
    RottaHubAPI.quoteCubage.mockResolvedValue({ data: { found: false } });
    const wrapper = mount(RottaContactProfile, {
      props: {
        contact: {
          id: 8,
          custom_attributes: {
            rotta_move_profile: { disassembly_items: '• Guarda-roupa\n• Cama' },
          },
        },
      },
    });
    await flushPromises();
    const no = () => wrapper.findAll('[role="radio"]')[1];

    const answer = index =>
      wrapper
        .findAll('[role="alertdialog"] .svc__actions button')
        [index].trigger('click');
    dispatch.mockReset();
    dispatch.mockResolvedValue();

    await no().trigger('click');
    expect(wrapper.find('[role="alertdialog"]').text()).toContain('Cama');
    expect(no().attributes('aria-checked')).toBe('false');

    await answer(0);
    expect(wrapper.find('[role="alertdialog"]').exists()).toBe(false);
    expect(wrapper.text()).toContain('Guarda-roupa');
    expect(dispatch).not.toHaveBeenCalled();

    await wrapper
      .find('button[aria-label="Tirar Cama da lista"]')
      .trigger('click');
    await answer(1);
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith('contacts/update', {
      id: 8,
      customAttributes: {
        rotta_move_profile: { disassembly_items: '• Guarda-roupa' },
        rotta_profile_typed_now: ['disassembly_items'],
      },
    });

    await no().trigger('click');
    await answer(1);
    await flushPromises();
    expect(no().attributes('aria-checked')).toBe('true');
  });
});
