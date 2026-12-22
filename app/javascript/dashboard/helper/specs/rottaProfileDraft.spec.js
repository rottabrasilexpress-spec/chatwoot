import {
  changedProfileFields,
  draftSummary,
  profileUpdate,
} from '../rottaProfileDraft';

describe('rottaProfileDraft', () => {
  it('finds only what the person changed', () => {
    expect(
      changedProfileFields(
        { origin: 'Campinas - SP', items: '', helpers_origin: 0 },
        { origin: ' Campinas - SP ', items: '1 sofá', helpers_origin: 0 }
      )
    ).toEqual({ items: '1 sofá' });
    expect(
      changedProfileFields({ helpers_origin: 0 }, { helpers_origin: 2 })
    ).toEqual({ helpers_origin: 2 });
    expect(changedProfileFields({ origin: 'A' }, { origin: '' })).toEqual({
      origin: '',
    });
  });

  it('sends the profile with the names of the typed fields', () => {
    expect(
      profileUpdate({ origin: 'A', extra: 1 }, { budget_value: 'R$ 7.700' })
    ).toEqual({
      rotta_move_profile: { origin: 'A', extra: 1, budget_value: 'R$ 7.700' },
      rotta_profile_typed_now: ['budget_value'],
    });
  });

  it('describes the changes in plain words', () => {
    expect(
      draftSummary({ items: '1 sofá\n2 camas', budget_value: '' }, 40)
    ).toEqual([
      { key: 'items', label: 'Lista de itens', value: '1 sofá, 2 camas' },
      { key: 'budget_value', label: 'Valor do transporte', value: '' },
    ]);
    expect(draftSummary({ origin: 'a'.repeat(50) }, 10)[0].value).toBe(
      `${'a'.repeat(10)}…`
    );
  });
});
