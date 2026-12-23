import { defineComponent, h } from 'vue';
import { flushPromises, mount } from '@vue/test-utils';
import { useSidebarKeyboardShortcuts } from './useSidebarKeyboardShortcuts';

const push = vi.fn();
vi.mock('vue-router', () => ({
  useRoute: () => ({ name: 'home' }),
  useRouter: () => ({ push }),
}));

describe('useSidebarKeyboardShortcuts', () => {
  it('opens the search with Ctrl K, even while typing a message', async () => {
    // With the menu open, RottaGlobalSearch takes the shortcut first.
    const wrapper = mount(
      defineComponent({
        setup() {
          useSidebarKeyboardShortcuts(vi.fn());
          return () => h('textarea');
        },
      }),
      { attachTo: document.body }
    );
    await flushPromises();
    const event = new KeyboardEvent('keydown', {
      key: 'k',
      code: 'KeyK',
      ctrlKey: true,
      bubbles: true,
      cancelable: true,
    });
    wrapper.get('textarea').element.dispatchEvent(event);
    expect(push).toHaveBeenCalledWith({ name: 'search' });
    expect(event.defaultPrevented).toBe(true);
    wrapper.unmount();
  });
});
