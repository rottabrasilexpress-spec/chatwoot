import { flushPromises, mount } from '@vue/test-utils';

import RottaContactProfile from '../RottaContactProfile.vue';
import ConversationAiAPI from 'dashboard/api/captain/conversationAi';
import RottaHubAPI from 'dashboard/api/rottaHub';

const dispatch = vi.fn();

vi.mock('dashboard/composables/store', async () => {
  const { ref } = await import('vue');
  return {
    useStore: () => ({ dispatch }),
    useMapGetter: () => ref([]),
  };
});

vi.mock('dashboard/api/rottaHub', () => ({
  default: { quoteCubage: vi.fn() },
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

  it('asks before switching assembly from yes to no', async () => {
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

    await no().trigger('click');
    expect(wrapper.find('[role="alertdialog"]').text()).toContain(
      '2 móveis saem'
    );
    expect(no().attributes('aria-checked')).toBe('false');

    await wrapper.find('.rp-confirm__cancel').trigger('click');
    expect(wrapper.find('[role="alertdialog"]').exists()).toBe(false);
    expect(wrapper.text()).toContain('Guarda-roupa');

    await no().trigger('click');
    await wrapper.find('.rp-confirm__ok').trigger('click');
    expect(no().attributes('aria-checked')).toBe('true');
    expect(wrapper.text()).toContain('Alterações não salvas');
  });
});
