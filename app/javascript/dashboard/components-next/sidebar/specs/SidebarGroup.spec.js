import { mount } from '@vue/test-utils';
import { reactive, ref } from 'vue';
import SidebarGroup from '../SidebarGroup.vue';

const route = reactive({ path: '/', name: '', params: {} });
const push = vi.hoisted(() => vi.fn());
const context = vi.hoisted(() => ({}));
vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => ({ push }),
}));
vi.mock('dashboard/composables/store.js', () => ({
  useMapGetter: () => ({ value: 0 }),
}));
vi.mock('../provider', () => ({
  useSidebarContext: () => context,
  usePopoverState: () => ({
    activePopover: { value: null },
    setActivePopover: vi.fn(),
    closeActivePopover: vi.fn(),
    scheduleClose: vi.fn(),
    cancelClose: vi.fn(),
  }),
}));

const at = (path, name) => Object.assign(route, { path, name });
const stage = { name: 'Budgets', label: 'Orçamentos', to: '/label/orc' };
const mountGroup = props =>
  mount(SidebarGroup, {
    props: {
      name: 'Conversation',
      label: 'Conversas',
      to: '/dashboard',
      activeOn: ['inbox_conversation'],
      badgeCount: 7,
      children: [stage],
      ...props,
    },
    global: {
      stubs: {
        Policy: { template: '<li><slot /></li>' },
        RouterLink: { props: ['to'], template: '<a :href="to"><slot /></a>' },
      },
    },
  });
const stages = wrapper => wrapper.find('ul');
const fold = wrapper => wrapper.find('.rotta-nav-fold');

describe('SidebarGroup with a page of its own', () => {
  beforeEach(() => {
    push.mockClear();
    const expandedItem = ref(null);
    Object.assign(context, {
      expandedItem,
      setExpandedItem: name => {
        expandedItem.value = expandedItem.value === name ? null : name;
      },
      resolvePath: to => to,
      resolvePermissions: () => [],
      resolveFeatureFlag: () => '',
      isAllowed: () => true,
      isCollapsed: ref(false),
      isResizing: ref(false),
    });
  });

  it('opens its page from the name, with the stages below', async () => {
    at('/label/other', 'x');
    const wrapper = mountGroup();
    const header = wrapper.find('.rotta-nav-header');
    expect(header.attributes('href')).toBe('/dashboard');
    expect(header.text()).toContain('7');
    await header.trigger('click');
    expect(push).not.toHaveBeenCalled();
    expect(stages(wrapper).isVisible()).toBe(true);
    // A second click never hides the stages.
    await header.trigger('click');
    expect(stages(wrapper).attributes('style') || '').not.toContain('none');
  });

  it('is the marked item while a conversation of the full list is open', () => {
    at('/conversations/9', 'inbox_conversation');
    expect(mountGroup().find('.rotta-nav-header').classes()).toContain(
      'is-active'
    );
  });

  it('leaves the mark to the stage that is open', () => {
    at('/label/orc', 'label_conversations');
    expect(mountGroup().find('.rotta-nav-header').classes()).not.toContain(
      'is-active'
    );
  });

  it('folds and shows the stages with the arrow, without leaving the page', async () => {
    at('/dashboard', 'home');
    const wrapper = mountGroup();
    await vi.waitFor(() =>
      expect(fold(wrapper).attributes('aria-expanded')).toBe('true')
    );
    await fold(wrapper).trigger('click');
    expect(stages(wrapper).attributes('style')).toContain('none');
    await fold(wrapper).trigger('click');
    expect(stages(wrapper).attributes('style') || '').not.toContain('none');
    expect(push).not.toHaveBeenCalled();
  });

  it('keeps the other groups as they were', async () => {
    at('/other', 'x');
    const wrapper = mountGroup({ to: null, name: 'Settings', activeOn: [] });
    expect(fold(wrapper).exists()).toBe(false);
    await wrapper.find('.rotta-nav-header').trigger('click');
    expect(push).toHaveBeenCalledWith('/label/orc');
  });

  it('goes to all conversations from the collapsed menu', async () => {
    at('/other', 'x');
    context.isCollapsed = ref(true);
    const wrapper = mountGroup();
    await wrapper.find('button').trigger('click');
    expect(push).toHaveBeenCalledWith('/dashboard');
  });
});
