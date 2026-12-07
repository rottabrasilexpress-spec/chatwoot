import { flushPromises, mount } from '@vue/test-utils';
import SearchAPI from 'dashboard/api/search';
import RottaGlobalSearch from './RottaGlobalSearch.vue';

const push = vi.fn();
vi.mock('vue-router', () => ({ useRouter: () => ({ push }) }));
vi.mock('dashboard/api/search', () => ({
  default: { conversations: vi.fn(), contacts: vi.fn() },
}));

const mountSearch = () =>
  mount(RottaGlobalSearch, {
    props: { accountId: 1 },
    attachTo: document.body,
    global: { stubs: { teleport: true, transition: false } },
  });

describe('RottaGlobalSearch', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    SearchAPI.conversations.mockResolvedValue({
      data: {
        payload: {
          conversations: [
            {
              id: 6781,
              contact: { name: '~Vinicius', phone_number: '+5583999727929' },
              message: { content: 'Biz então' },
            },
          ],
        },
      },
    });
    SearchAPI.contacts.mockResolvedValue({
      data: {
        payload: {
          contacts: [
            { id: 9, name: 'Vinicius', phone_number: '+5583999727929' },
          ],
        },
      },
    });
  });

  afterEach(() => {
    vi.useRealTimers();
    document.body.innerHTML = '';
  });

  it('lists conversations and contacts while typing, without the "~"', async () => {
    const wrapper = mountSearch();
    const input = wrapper.get('input');
    await input.trigger('focus');
    await input.setValue('vini');
    vi.advanceTimersByTime(250);
    await flushPromises();

    expect(SearchAPI.conversations).toHaveBeenCalledWith({ q: 'vini' });
    const text = document.body.textContent;
    expect(text).toContain('Conversas');
    expect(text).toContain('Contatos');
    expect(text).toContain('Biz então');
    expect(text).toContain('83999727929');
    expect(text).not.toContain('~Vinicius');
    wrapper.unmount();
  });

  it('opens the highlighted conversation on Enter and keeps the term', async () => {
    const wrapper = mountSearch();
    const input = wrapper.get('input');
    await input.trigger('focus');
    await input.setValue('vini');
    vi.advanceTimersByTime(250);
    await flushPromises();
    await wrapper.get('form').trigger('submit');

    expect(push).toHaveBeenCalledWith({
      name: 'inbox_conversation',
      params: { accountId: 1, conversation_id: 6781 },
    });
    expect(input.element.value).toBe('vini');
    wrapper.unmount();
  });

  it('focuses the field on Ctrl+K before any other shortcut sees it', async () => {
    const wrapper = mountSearch();
    const other = vi.fn();
    document.addEventListener('keydown', other);
    window.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'k', ctrlKey: true, bubbles: true })
    );

    expect(document.activeElement).toBe(wrapper.get('input').element);
    expect(other).not.toHaveBeenCalled();
    document.removeEventListener('keydown', other);
    wrapper.unmount();
  });
});
