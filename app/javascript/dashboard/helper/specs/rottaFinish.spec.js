import {
  askedText,
  finishChecks,
  finishPause,
  isFreshlyPaid,
  signingPause,
  signingText,
  signingWhen,
} from '../rottaFinish';

const TODAY = '2026-12-24';
const NOW = new Date('2026-12-24T10:30:00-03:00');
const finish = extra => ({
  ready: true,
  delivered: true,
  delivery_on: '2026-12-23',
  paid: true,
  total: 3000,
  remaining: 0,
  parcels: 3,
  paid_parcels: 3,
  contract: 'signed',
  inventory: 'signed',
  other_move: false,
  attention: false,
  ...extra,
});
const check = (row, key) =>
  finishChecks(row, TODAY, NOW).find(item => item.key === key);

describe('signingWhen', () => {
  const at = (deadline, level = 'waiting') =>
    signingWhen({ level, deadline_at: deadline }, NOW);

  it('counts the days a person has, not the clock of ClickSign', () => {
    // 0h56 of the 25th is tonight for whoever has to sign.
    expect(at('2026-12-25T03:56:00Z')).toEqual({
      text: 'Vence hoje à noite',
      tone: 'alert',
    });
    expect(at('2026-12-24T21:00:00Z').text).toBe('Vence hoje às 18h');
    expect(at('2026-12-25T18:08:00Z')).toEqual({
      text: 'Vence amanhã às 15h',
      tone: 'soon',
    });
    expect(at('2026-12-28T18:08:00Z').text).toBe('Vence em 28/12');
  });

  it('says when it is too late or went to another number', () => {
    expect(at('2026-12-18T20:34:00Z', 'expired').text).toBe('Venceu em 18/12');
    expect(at('2026-12-24T12:00:00Z').tone).toBe('alert');
    expect(at('2026-12-28T12:00:00Z', 'wrong').text).toBe(
      'Foi para o número errado'
    );
  });
});

describe('the last payment', () => {
  const row = extra => ({ finish: finish(extra), signing: [] });

  it('asks at once when it was paid today or yesterday', () => {
    expect(isFreshlyPaid(row({ paid_on: '2026-12-24' }), TODAY)).toBe(true);
    expect(isFreshlyPaid(row({ paid_on: '2026-12-23' }), TODAY)).toBe(true);
    expect(isFreshlyPaid(row({ paid_on: '2026-12-20' }), TODAY)).toBe(false);
    expect(isFreshlyPaid(row({ paid_on: null }), TODAY)).toBe(false);
  });

  it('waits for the day after a delivery that is still ahead', () => {
    const ahead = row({ delivered: false, delivery_on: '2026-12-28' });
    expect(finishPause(ahead, TODAY)).toBe('em 29/12');
    expect(finishPause(row(), TODAY)).toBe('amanhã');
    expect(check(ahead, 'delivery').text).toBe(
      'A entrega está marcada para 28/12'
    );
    const blank = row({ delivered: false, delivery_on: null });
    expect(check(blank, 'delivery').tone).toBe('ask');
  });
});

describe('finishChecks', () => {
  it('shows what proves the delivery and the payment', () => {
    const proof = { quote: 'Descarregado', said_by: 'equipe' };
    const row = { finish: finish(), proof, signing: [] };
    expect(check(row, 'delivery')).toMatchObject({
      tone: 'ok',
      text: 'Entregue ontem',
      quote: 'Descarregado',
      detail: 'A IA leu o que a equipe escreveu',
    });
    expect(check(row, 'payment').detail).toBe('R$ 3.000,00 em 3 parcelas');
    expect(finishChecks(row, TODAY, NOW).map(({ tone }) => tone)).toEqual([
      'ok',
      'ok',
      'ok',
      'ok',
    ]);
  });

  it('asks a person when nobody said it was delivered', () => {
    const row = { finish: finish({ delivered: false }), signing: [] };
    expect(check(row, 'delivery')).toMatchObject({
      tone: 'ask',
      text: 'A entrega era ontem',
    });
  });

  it('says what is still missing', () => {
    const row = {
      finish: finish({
        paid: false,
        remaining: 1000,
        paid_parcels: 2,
        inventory: 'partial',
        attention: true,
      }),
      signing: [
        {
          doc: 'inventory',
          level: 'today',
          deadline_at: '2026-12-25T03:56:00Z',
        },
      ],
    };
    expect(check(row, 'payment').text).toBe('Falta receber R$ 1.000,00');
    expect(check(row, 'inventory')).toMatchObject({
      tone: 'warn',
      detail: 'Vence hoje à noite. Depois de finalizar, o chat não pede mais.',
    });
    expect(check(row, 'attention').tone).toBe('warn');
  });
});

describe('signingText', () => {
  const row = extra => ({
    name: 'MARIA EXEMPLO',
    doc: 'inventory',
    level: 'waiting',
    over: false,
    deadline_at: '2026-12-18T20:34:00Z',
    ...extra,
  });

  it('writes about the new link when the document goes out again', () => {
    const sent = { deadline_at: '2027-01-27T20:34:00Z' };
    const text = signingText(row({ level: 'expired' }), {
      withLink: true,
      sent,
    });
    expect(text).toContain('venceu em *18/12*');
    expect(text).toContain('O link vale até *27/01*.');
    // Without the new link, it only says that one is coming.
    expect(signingText(row({ level: 'expired' }))).toContain(
      'Vou pedir um link novo'
    );
  });

  it('says when the notice comes back', () => {
    expect(signingPause('today')).toBe('em 4 horas');
    expect(signingPause('waiting')).toBe('amanhã');
    expect(signingPause('expired')).toBe('em 3 dias');
  });
});

describe('askedText', () => {
  it('tells who already asked the client', () => {
    const asked = { at: '2026-12-23T19:20:00Z', by: 'Caio', how: 'chat' };
    expect(askedText(asked, TODAY)).toBe('Avisado ontem às 16:20 por Caio');
    expect(askedText(null, TODAY)).toBe('');
  });
});
