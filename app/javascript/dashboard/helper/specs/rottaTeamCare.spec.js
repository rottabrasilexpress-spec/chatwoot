import {
  formatPhone,
  hoursText,
  permissionGroups,
  phoneReady,
} from '../rottaTeam';

describe('rottaTeam: invites and care', () => {
  it('formats the number as it is typed', () => {
    expect(formatPhone('11')).toBe('11');
    expect(formatPhone('11987')).toBe('(11) 987');
    expect(formatPhone('11987654321')).toBe('(11) 98765-4321');
    expect(formatPhone('+55 (11) 98765-4321')).toBe('(11) 98765-4321');
  });

  it('only sends a full mobile number', () => {
    expect(phoneReady('(11) 98765-4321')).toBe(true);
    expect(phoneReady('(11) 8765-4321')).toBe(false);
    expect(phoneReady('')).toBe(false);
  });

  it('says the working hours in words', () => {
    expect(hoursText(null)).toBe('Sem limite de horário');
    expect(
      hoursText({ days: [5, 1, 2, 3, 4], from: '08:00', to: '18:00' })
    ).toBe('Segunda a sexta, das 08:00 às 18:00');
    expect(hoursText({ days: [0, 6], from: '09:00', to: '12:00' })).toBe(
      'Dom, Sáb, das 09:00 às 12:00'
    );
  });

  it('keeps the order of the server in the groups', () => {
    const list = [
      { key: 'a', group: 'X' },
      { key: 'b', group: 'Y' },
      { key: 'c', group: 'X' },
    ];
    expect(
      permissionGroups(list).map(({ name, items }) => [name, items.length])
    ).toEqual([
      ['X', 2],
      ['Y', 1],
    ]);
  });
});
