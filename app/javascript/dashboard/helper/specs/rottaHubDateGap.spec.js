import { hubDateGap } from '../rottaPickup';

const today = '2026-12-22';
const move = (collection_date, delivery_date = null, status = 'active') => ({
  collection_date,
  delivery_date,
  status,
});
const hub = (...dates) => [move(...dates)];

describe('hubDateGap', () => {
  it('is quiet when the dates match or there is nothing to compare', () => {
    const chat = { starts_on: '2027-01-07', delivery_on: '2027-01-12' };
    expect(hubDateGap(chat, hub('2027-01-07', '2027-01-12'), today)).toBeNull();
    expect(
      hubDateGap(chat, hub('2027-01-07T00:00:00Z', null), today)
    ).toBeNull();
    expect(hubDateGap(chat, null, today)).toBeNull();
    expect(hubDateGap(null, hub('2027-01-07'), today)).toBeNull();
    expect(hubDateGap(chat, hub(null), today)).toBeNull();
    expect(
      hubDateGap(
        { starts_on: '2027-01-07' },
        hub('2027-01-07', '2027-01-20'),
        today
      )
    ).toBeNull();
  });

  it('accepts any day inside a collection window', () => {
    const chat = { starts_on: '2027-01-05', ends_on: '2027-01-09' };
    expect(hubDateGap(chat, hub('2027-01-09'), today)).toBeNull();
    expect(hubDateGap(chat, hub('2027-01-10'), today)).toEqual({
      pickup: '2027-01-10',
      delivery: '',
    });
  });

  it('tells the hub day of what is different', () => {
    const chat = { starts_on: '2027-01-07', delivery_on: '2027-01-12' };
    expect(hubDateGap(chat, hub('2027-01-09', '2027-01-14'), today)).toEqual({
      pickup: '2027-01-09',
      delivery: '2027-01-14',
    });
    expect(hubDateGap(chat, hub('2027-01-07', '2027-01-14'), today)).toEqual({
      pickup: '',
      delivery: '2027-01-14',
    });
  });

  it('compares with the move collected on the chat date', () => {
    const chat = { starts_on: '2027-01-07', delivery_on: '2027-01-12' };
    const other = move('2027-01-20', '2027-01-25');
    expect(
      hubDateGap(chat, [other, move('2027-01-07', '2027-01-12')], today)
    ).toBeNull();
    expect(
      hubDateGap(chat, [other, move('2027-01-07', '2027-01-11')], today)
    ).toEqual({ pickup: '', delivery: '2027-01-11' });
  });

  it('ignores an earlier move of the same client', () => {
    const chat = { starts_on: '2027-01-07' };
    expect(hubDateGap(chat, hub('2026-11-02'), today)).toBeNull();
    expect(
      hubDateGap(chat, hub('2027-01-09', null, 'finished'), today)
    ).toBeNull();
  });
});
