import { cubageView, listKey } from '../rottaCubage';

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
