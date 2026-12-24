import {
  distance,
  futurePlan,
  monthChoices,
  moveLeaf,
  moveReason,
  moveTitle,
  nextStep,
  suggestMove,
} from '../rottaFutureMove';

const TODAY = '2026-12-24';

describe('rottaFutureMove', () => {
  it('plans the messages 45 and 20 days before the move', () => {
    expect(
      futurePlan({ date: '2027-04-01', precision: 'month' }, TODAY)
    ).toEqual([
      { kind: 'touch', day: '2027-02-15' },
      { kind: 'touch', day: '2027-03-12' },
      { kind: 'move', day: '2027-04-01' },
    ]);
  });

  it('keeps one message when the move is close, and none on the eve', () => {
    expect(futurePlan({ date: '2027-01-20', precision: 'day' }, TODAY)).toEqual(
      [
        { kind: 'touch', day: '2026-12-31' },
        { kind: 'move', day: '2027-01-20' },
      ]
    );
    expect(
      futurePlan({ date: '2027-01-05', precision: 'day' }, TODAY)[0].day
    ).toBe('2026-12-27');
    expect(futurePlan({ date: '2026-12-26', precision: 'day' }, TODAY)).toEqual(
      [{ kind: 'move', day: '2026-12-26' }]
    );
  });

  it('asks the month in 30 days when nobody knows the date', () => {
    expect(futurePlan({ date: null, precision: 'none' }, TODAY)).toEqual([
      { kind: 'ask', day: '2027-01-23' },
    ]);
  });

  it('writes the date the way the client gave it', () => {
    expect(moveTitle({ date: '2027-03-01', precision: 'month' })).toBe(
      'Março de 2027'
    );
    expect(moveTitle({ date: '2027-03-09', precision: 'day' })).toBe(
      '9 de março de 2027'
    );
    expect(moveTitle({ precision: 'none' })).toBe('Ainda sem data');
    expect(moveLeaf({ date: '2027-03-09', precision: 'day' })).toEqual({
      top: 'mar',
      main: '9',
    });
    expect(moveLeaf({ date: '2027-03-01', precision: 'month' })).toEqual({
      top: '2027',
      main: 'mar',
    });
    expect(distance('2027-03-01', TODAY, 'month')).toBe('faltam 10 semanas');
    expect(distance('2026-12-01', TODAY)).toBe('já passou');
  });

  it('offers the next twelve months across the year', () => {
    const months = monthChoices(TODAY);
    expect(months).toHaveLength(12);
    expect(months[0]).toEqual({
      value: '2026-12-01',
      name: 'dezembro',
      year: '2026',
    });
    expect(months[11].value).toBe('2027-11-01');
  });

  it('says who gave the date', () => {
    expect(moveReason({ source: 'client', said: 'só em março' })).toBe(
      'O cliente disse “só em março”'
    );
    expect(moveReason({ source: 'quote', said: 'Março/2027' })).toBe(
      'No orçamento está “Março/2027”'
    );
    expect(moveReason({ source: 'person', updated_by: 'Kelvin' })).toBe(
      'Marcada por Kelvin'
    );
    expect(moveReason({ source: 'quote', said: '' })).toMatch(/ainda não/);
  });

  it('explains what happens next, and why it waits', () => {
    const at = '2027-01-15T12:00:00Z';
    expect(
      nextStep({ status: 'active', next_kind: 'touch', next_at: at }, TODAY)
        .text
    ).toBe('A próxima mensagem sai em 15/01 e oferece atualizar o orçamento.');
    expect(
      nextStep({ status: 'active', hold_reason: 'caio', next_at: at }, TODAY)
        .tone
    ).toBe('wait');
    expect(nextStep({ status: 'failed', error: 'X' }, TODAY)).toEqual({
      tone: 'problem',
      text: 'X',
    });
    expect(nextStep(null, TODAY).tone).toBe('calm');
    expect(
      nextStep(
        { status: 'active', next_kind: 'ask', next_at: '2026-12-24T18:00:00Z' },
        TODAY
      ).text
    ).toBe('Pergunto o mês da mudança hoje.');
  });

  it('reads the date already written in the profile', () => {
    expect(suggestMove('15/03/2027', TODAY)).toEqual({
      date: '2027-03-15',
      precision: 'day',
    });
    expect(suggestMove('A definir (março)', TODAY)).toEqual({
      date: '2027-03-01',
      precision: 'month',
    });
    expect(suggestMove('Dezembro', TODAY).date).toBe('2026-12-01');
    expect(suggestMove('10/02', TODAY).date).toBe('2027-02-10');
    ['', 'A combinar', '31/02/2027', '10/10/2026'].forEach(text =>
      expect(suggestMove(text, TODAY).precision).toBe('none')
    );
  });
});
