import { cubageView, listKey, lowPriceAlert } from '../rottaCubage';

const items = '• [1] Sofá\n• [2] Cadeiras';
const quote = {
  cubage: 16,
  vehicle: 'VUC',
  item_cubage: [{ name: 'Sofá', m3: 2 }],
};
const check = m3 => ({
  m3,
  vehicle: 'Caminhão 3/4',
  list_key: listKey(items),
  items: [{ name: 'Sofá', m3 }],
});

describe('cubageView', () => {
  it('never shows less than the calculator', () => {
    expect(cubageView({ quote, check: check(12), items })).toMatchObject({
      m3: 16,
      vehicle: 'VUC',
      fromCheck: false,
      measured: 12,
    });
  });

  it('takes the new count when it is bigger, with its own truck and rows', () => {
    const view = cubageView({ quote, check: check(20), items });
    expect(view).toMatchObject({
      m3: 20,
      vehicle: 'Caminhão 3/4',
      fromCheck: true,
      calculated: 16,
    });
    expect(view.rows[0].m3).toBe(20);
  });

  it('forgets a check of another list, but not for bullets or spaces', () => {
    const other = cubageView({
      quote,
      check: check(20),
      items: `${items}\n[1] Fogão`,
    });
    expect(other).toMatchObject({ m3: 16, measured: null, outdated: true });
    expect(
      cubageView({
        quote,
        check: check(20),
        items: '[1]  Sofá\n- [2] cadeiras',
      }).m3
    ).toBe(20);
  });

  it('works without a quote and says nothing without both', () => {
    expect(cubageView({ quote: null, check: check(9), items })).toMatchObject({
      m3: 9,
      calculated: null,
    });
    expect(cubageView({ quote: null, check: null, items })).toBeNull();
  });
});

describe('lowPriceAlert', () => {
  const priced = {
    ...quote,
    priced_cubage: 16,
    km: 1000,
    with_services: 5000,
    transport_only: 4400,
  };
  const alert = (m3, charged, extra = {}) => {
    const full = { ...priced, ...extra };
    return lowPriceAlert({
      view: cubageView({ quote: full, check: check(m3), items }),
      quote: full,
      charged,
    });
  };

  it('says how much the table would add in the next bracket', () => {
    // 1.000 km x 1,35 x (2,75 - 2,5)
    expect(alert(20, 5000).extra).toBeCloseTo(337.5);
    expect(alert(20, null).extra).toBeCloseTo(337.5);
  });

  it('is quiet when the bracket is the same or the count is smaller', () => {
    expect(alert(17.9, 5000)).toBeNull();
    expect(alert(18, 5000)).toBeNull();
    expect(alert(12, 5000)).toBeNull();
  });

  it('is quiet when the team already charged the difference', () => {
    expect(alert(20, 5400)).toBeNull();
    expect(alert(20, 5200)).not.toBeNull();
    // Only the transport was contracted: compared with its own price.
    expect(alert(20, 4400)).not.toBeNull();
  });

  it('starts from the cubage that was priced, not from the one shown', () => {
    expect(alert(20, 5000, { cubage: 19, priced_cubage: 16 })).not.toBeNull();
    expect(alert(20, 5000, { cubage: 19, priced_cubage: 19 })).toBeNull();
  });

  it('warns without an amount when the quote has no distance', () => {
    expect(alert(20, 5000, { km: null })).toEqual({ extra: null });
    expect(lowPriceAlert({ view: null, quote: null, charged: 1 })).toBeNull();
  });
});
