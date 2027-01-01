import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import RottaAnnouncementsAPI from 'dashboard/api/rottaAnnouncements';
import {
  confirmReading,
  inbox,
  loadAnnouncements,
  nextAnnouncement,
  readLater,
  when,
} from '../rottaAnnouncements';

vi.mock('dashboard/api/rottaAnnouncements', () => ({
  default: { pending: vi.fn(), read: vi.fn() },
}));

describe('rottaAnnouncements', () => {
  beforeEach(async () => {
    vi.useFakeTimers();
    Object.assign(inbox, { list: [], later: [] });
    RottaAnnouncementsAPI.pending.mockResolvedValue({
      data: { announcements: [{ id: 1 }, { id: 2 }] },
    });
    RottaAnnouncementsAPI.read.mockResolvedValue({});
    await loadAnnouncements();
  });
  afterEach(() => vi.useRealTimers());

  it('shows one at a time, and the next after the reading', async () => {
    expect(nextAnnouncement.value.id).toBe(1);
    await confirmReading(1);
    expect(nextAnnouncement.value.id).toBe(2);
  });

  it('brings back after an hour what was left for later', () => {
    readLater(1);
    readLater(2);
    expect(nextAnnouncement.value).toBe(undefined);
    vi.advanceTimersByTime(60 * 60 * 1000);
    expect(nextAnnouncement.value.id).toBe(1);
  });

  it('keeps it on the screen when the reading was not saved', async () => {
    RottaAnnouncementsAPI.read.mockRejectedValue(new Error('offline'));
    await expect(confirmReading(1)).rejects.toThrow();
    expect(nextAnnouncement.value.id).toBe(1);
  });

  it('keeps what it has when the server does not answer', async () => {
    RottaAnnouncementsAPI.pending.mockRejectedValue(new Error('offline'));
    await loadAnnouncements();
    expect(inbox.list).toHaveLength(2);
  });

  it('says today in the time of São Paulo', () => {
    const now = new Date('2027-01-02T01:00:00Z');
    expect(when('2027-01-01T12:05:00Z', now)).toBe('Hoje, 09:05');
    expect(when('2026-12-31T12:05:00Z', now)).toBe('31/12, 09:05');
  });
});
