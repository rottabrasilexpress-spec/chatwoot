import { actText, dayText, moveDay, spent } from '../rottaTeamActivity';
import { may, teamWindow } from '../rottaTeam';

describe('rottaTeamActivity', () => {
  it('walks the days across months and years', () => {
    expect(moveDay('2027-01-01', -1)).toBe('2026-12-31');
    expect(moveDay('2027-02-28', 1)).toBe('2027-03-01');
  });

  it('names today and yesterday', () => {
    expect(dayText('2027-01-01', '2027-01-01')).toBe('Hoje');
    expect(dayText('2026-12-31', '2027-01-01')).toBe('Ontem');
    expect(dayText('2026-12-30', '2027-01-01')).toContain('30/12');
  });

  it('says the time in hours and minutes', () => {
    expect(spent(0)).toBe('0 min');
    expect(spent(3600)).toBe('1 h');
    expect(spent(15300)).toBe('4 h 15 min');
  });

  it('joins messages in a row', () => {
    expect(actText({ kind: 'message', times: 3, text: 'x' })).toBe(
      'Enviou 3 mensagens'
    );
    expect(actText({ kind: 'label', times: 1, text: 'Pôs kelvin' })).toBe(
      'Pôs kelvin'
    );
  });

  it('lets everybody but the agents do everything', () => {
    teamWindow.can = null;
    expect(may('payments')).toBe(true);
    teamWindow.can = { payments: false, labels: true };
    expect(may('payments')).toBe(false);
    expect(may('labels')).toBe(true);
    teamWindow.can = null;
  });
});
