import { flushPromises, shallowMount } from '@vue/test-utils';
import MoveDialog from '../MoveDialog.vue';
import MoveAsk from '../MoveAsk.vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { moveDialog } from 'dashboard/helper/moveDialog';
import { setProfileEditing } from 'dashboard/composables/useProfileDrafts';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vuex', () => ({
  useStore: () => ({
    dispatch: vi.fn(),
    getters: { 'contacts/getContact': () => null },
  }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/helper/hubJob', () => ({
  hubReason: () => 'recusado',
  waitHubJob: vi.fn().mockRejectedValue(new Error('parou aqui')),
}));
vi.mock('dashboard/api/rottaHub', () => ({
  default: { documents: vi.fn() },
}));

const Shell = { template: '<div><slot name="center" /><slot /></div>' };

describe('MoveDialog', () => {
  afterEach(() => setProfileEditing(7, false));

  it('waits for the profile to be saved before another transport begins', async () => {
    RottaHubAPI.documents.mockResolvedValue({
      data: { number: 1, since: '2026-12-20', job_id: 'x' },
    });
    Object.assign(moveDialog, {
      contactId: 7,
      contact: { id: 7, name: 'Maria' },
      conversationId: 10,
      freightId: 'a',
      choice: 'new',
    });
    const wrapper = shallowMount(MoveDialog, {
      global: { stubs: { RottaWindow: Shell } },
    });
    await flushPromises();
    const ask = wrapper.findComponent(MoveAsk);
    const started = () =>
      RottaHubAPI.documents.mock.calls.filter(([, p]) => p.op === 'new_move');

    setProfileEditing(7, true);
    ask.vm.$emit('run');
    await flushPromises();
    expect(started()).toHaveLength(0);
    expect(ask.props('error')).toContain('Perfil da mudança');

    setProfileEditing(7, false);
    ask.vm.$emit('run');
    await flushPromises();
    expect(started()).toHaveLength(1);
  });
});
