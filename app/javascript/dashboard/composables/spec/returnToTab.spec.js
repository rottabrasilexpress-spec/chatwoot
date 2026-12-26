import { mount } from '@vue/test-utils';
import rottaFollowUpAPI from 'dashboard/api/rottaFollowUp';
import {
  resetRottaFollowUpAlertsForTests,
  useRottaFollowUpAlerts,
} from '../useRottaFollowUpAlerts';

describe('coming back to the tab', () => {
  it('asks for the follow-up alerts only when the last answer is old', async () => {
    vi.useFakeTimers();
    const create = vi
      .spyOn(rottaFollowUpAPI, 'create')
      .mockResolvedValue({ data: { alerts: [] } });
    const screen = mount({
      setup() {
        useRottaFollowUpAlerts();
        return () => null;
      },
    });
    await vi.advanceTimersByTimeAsync(10000);
    document.dispatchEvent(new Event('visibilitychange'));
    expect(create).toHaveBeenCalledTimes(1);

    await vi.advanceTimersByTimeAsync(55000);
    document.dispatchEvent(new Event('visibilitychange'));
    expect(create).toHaveBeenCalledTimes(2);

    screen.unmount();
    resetRottaFollowUpAlertsForTests();
    vi.useRealTimers();
    vi.restoreAllMocks();
  });
});
