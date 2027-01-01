import { beforeEach, describe, expect, it } from 'vitest';
import {
  GROUPS,
  closeTeam,
  leads,
  openTeam,
  reportArrived,
  roleOf,
  teamWindow,
} from '../rottaTeam';

describe('rottaTeam', () => {
  beforeEach(() => {
    closeTeam();
    Object.assign(teamWindow, {
      role: 'master',
      tab: 'people',
      waiting: 0,
      notice: null,
      arrived: 0,
    });
  });

  it('only gives the window to who leads', () => {
    const seen = ['master', 'manager', 'agent', ''].map(role => {
      teamWindow.role = role;
      return leads();
    });
    expect(seen).toEqual([true, true, false, false]);
  });

  it('opens on the reports when there is something new', () => {
    openTeam();
    expect(teamWindow.tab).toBe('people');
    teamWindow.waiting = 1;
    openTeam();
    expect(teamWindow.tab).toBe('reports');
  });

  it('never opens the reports for the manager', () => {
    teamWindow.role = 'manager';
    openTeam('reports');
    expect(teamWindow.tab).toBe('people');
  });

  it('tells about a report unless the list is being read', () => {
    reportArrived({ number: 1 });
    expect(teamWindow.notice).toEqual({ number: 1 });
    openTeam('reports');
    expect(teamWindow.notice).toBe(null);
    reportArrived({ number: 2 });
    expect(teamWindow.notice).toBe(null);
    expect(teamWindow.waiting).toBe(2);
    teamWindow.minimized = true;
    reportArrived({ number: 3 });
    expect(teamWindow.notice).toEqual({ number: 3 });
  });

  it('puts each status in one group only', () => {
    const groups = GROUPS.filter(({ key }) => key !== 'all');
    const all = 'new looking approval fixed guided later closed'.split(' ');
    all.forEach(status => {
      expect(groups.filter(({ has }) => has(status))).toHaveLength(1);
    });
  });

  it('has a name for an account without a role', () => {
    expect(roleOf(null).name).toBe('Sem cargo');
  });
});
