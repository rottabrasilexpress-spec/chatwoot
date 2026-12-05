import { flushPromises, mount } from '@vue/test-utils';
import { ref } from 'vue';
import api from 'dashboard/api/rottaFollowUp';
import RottaFollowUpAlertsBanner from '../RottaFollowUpAlertsBanner.vue';
import {
  ALERTS_POLL_INTERVAL_MS,
  resetRottaFollowUpAlertsForTests,
} from 'dashboard/composables/useRottaFollowUpAlerts';

const push = vi.fn();
const isAdmin = ref(true);

vi.mock('dashboard/api/rottaFollowUp', () => ({
  default: { create: vi.fn() },
}));
vi.mock('vue-router', () => ({ useRouter: () => ({ push }) }));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref(1),
}));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin }),
}));

const disconnected = {
  key: 'whatsapp_disconnected',
  severity: 'critical',
  message: 'O WhatsApp da Rotta está desconectado.',
};
const failed = {
  key: 'send_failed',
  severity: 'critical',
  message: '2 follow-ups falharam no envio nas últimas 24 horas.',
  count: 2,
};

const banner = wrapper =>
  wrapper.find('[data-test-id="rotta-follow-up-alerts-banner"]');

describe('RottaFollowUpAlertsBanner', () => {
  let wrapper;

  beforeEach(() => {
    vi.useFakeTimers();
    resetRottaFollowUpAlertsForTests();
    window.sessionStorage.clear();
    api.create.mockReset();
    push.mockReset();
    isAdmin.value = true;
    Object.defineProperty(document, 'hidden', {
      configurable: true,
      value: false,
    });
  });

  afterEach(() => {
    wrapper?.unmount();
    vi.useRealTimers();
  });

  it('stays hidden while there is nothing to report', async () => {
    api.create.mockResolvedValue({ data: { ok: true, alerts: [] } });
    wrapper = mount(RottaFollowUpAlertsBanner);
    await flushPromises();

    expect(api.create).toHaveBeenCalledWith({ action: 'alerts' });
    expect(banner(wrapper).exists()).toBe(false);
  });

  it('shows the first alert, counts the others and opens the follow-up page', async () => {
    api.create.mockResolvedValue({
      data: { ok: true, alerts: [disconnected, failed] },
    });
    wrapper = mount(RottaFollowUpAlertsBanner);
    await flushPromises();

    expect(banner(wrapper).text()).toContain(disconnected.message);
    expect(banner(wrapper).text()).toContain('+1 outro aviso');
    expect(banner(wrapper).classes()).toContain('bg-n-ruby-3');

    await wrapper.find('button').trigger('click');
    expect(push).toHaveBeenCalledWith({
      name: 'rotta_follow_up',
      params: { accountId: 1 },
    });
  });

  it('keeps a dismissed set hidden but shows the banner again when alerts change', async () => {
    api.create.mockResolvedValue({ data: { ok: true, alerts: [failed] } });
    wrapper = mount(RottaFollowUpAlertsBanner);
    await flushPromises();

    await wrapper.find('[aria-label="Dispensar aviso"]').trigger('click');
    expect(banner(wrapper).exists()).toBe(false);

    api.create.mockResolvedValue({
      data: { ok: true, alerts: [failed, disconnected] },
    });
    vi.advanceTimersByTime(ALERTS_POLL_INTERVAL_MS);
    await flushPromises();
    expect(banner(wrapper).exists()).toBe(true);
  });

  it('keeps the last known alerts when a refresh fails', async () => {
    api.create.mockResolvedValueOnce({ data: { ok: true, alerts: [failed] } });
    wrapper = mount(RottaFollowUpAlertsBanner);
    await flushPromises();

    api.create.mockRejectedValueOnce(new Error('offline'));
    vi.advanceTimersByTime(ALERTS_POLL_INTERVAL_MS);
    await flushPromises();
    expect(banner(wrapper).text()).toContain(failed.message);
  });

  it('does not poll for agents who cannot open the follow-up page', async () => {
    isAdmin.value = false;
    wrapper = mount(RottaFollowUpAlertsBanner);
    await flushPromises();
    vi.advanceTimersByTime(ALERTS_POLL_INTERVAL_MS * 2);

    expect(api.create).not.toHaveBeenCalled();
    expect(banner(wrapper).exists()).toBe(false);
  });

  it('skips polls while the tab is hidden', async () => {
    api.create.mockResolvedValue({ data: { ok: true, alerts: [] } });
    wrapper = mount(RottaFollowUpAlertsBanner);
    await flushPromises();
    Object.defineProperty(document, 'hidden', {
      configurable: true,
      value: true,
    });
    vi.advanceTimersByTime(ALERTS_POLL_INTERVAL_MS * 3);

    expect(api.create).toHaveBeenCalledTimes(1);
  });
});
