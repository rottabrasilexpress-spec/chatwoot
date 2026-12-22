import { flushPromises, mount } from '@vue/test-utils';
import ProfileDraftDialog from '../ProfileDraftDialog.vue';
import {
  keepProfileDraft,
  pendingProfileDraft,
  takeProfileDraft,
} from 'dashboard/composables/useProfileDrafts';

const dispatch = vi.fn();
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({
    dispatch,
    getters: {
      'contacts/getContact': () => ({
        custom_attributes: { rotta_move_profile: { origin: 'Campinas - SP' } },
      }),
    },
  }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const button = text =>
  [...document.querySelectorAll('dialog button')].find(
    item => item.textContent.trim() === text
  );

describe('ProfileDraftDialog', () => {
  let wrapper;
  beforeEach(async () => {
    vi.useFakeTimers();
    HTMLDialogElement.prototype.showModal = vi.fn(function show() {
      this.open = true;
    });
    HTMLDialogElement.prototype.close = vi.fn(function close() {
      this.open = false;
    });
    dispatch.mockReset();
    keepProfileDraft({
      contactId: 1,
      name: 'Maria',
      changed: { budget_value: 'R$ 7.700,00', items: '' },
    });
    vi.advanceTimersByTime(400);
    wrapper = mount(ProfileDraftDialog);
    await flushPromises();
  });
  afterEach(() => {
    wrapper.unmount();
    takeProfileDraft(1);
    vi.useRealTimers();
  });

  it('shows whose profile it is and what changed', () => {
    const text = document.querySelector('dialog').textContent;
    expect(text).toContain('Salvar as alterações de Maria?');
    expect(text).toContain('Valor do transporte');
    expect(text).toContain('R$ 7.700,00');
    expect(text).toContain('Apagado');
    expect(HTMLDialogElement.prototype.showModal).toHaveBeenCalled();
  });

  it('saves to the client who was edited', async () => {
    dispatch.mockResolvedValue();
    button('Salvar').click();
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith('contacts/update', {
      id: 1,
      customAttributes: {
        rotta_move_profile: {
          origin: 'Campinas - SP',
          budget_value: 'R$ 7.700,00',
          items: '',
        },
        rotta_profile_typed_now: ['budget_value', 'items'],
      },
    });
    expect(pendingProfileDraft.value).toBeNull();
  });

  it('keeps the question open when the save fails', async () => {
    dispatch.mockRejectedValue(new Error('offline'));
    button('Salvar').click();
    await flushPromises();
    expect(document.querySelector('dialog').textContent).toContain(
      'Não foi possível salvar'
    );
    expect(pendingProfileDraft.value).not.toBeNull();
  });

  it('discards only when asked', async () => {
    button('Descartar').click();
    await flushPromises();
    expect(dispatch).not.toHaveBeenCalled();
    expect(pendingProfileDraft.value).toBeNull();
  });
});
