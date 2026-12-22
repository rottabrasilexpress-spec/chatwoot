import {
  currentPaymentFreight,
  dueText,
  groupOverview,
  logText,
  parseMoney,
  paymentMark,
  paymentView,
  reviewText,
  sourceText,
} from '../rottaPayments';

const now = new Date('2026-12-22T15:00:00-03:00');
const freight = (paid = [], extra = {}) => ({
  id: 'f1',
  status: 'active',
  docs: { contract: { state: 'signed', done_at: '2026-12-21T23:30:00-03:00' } },
  payments: {
    total: 5500,
    stages: [
      ['sinal', 20, 1100, '2026-12-23'],
      ['coleta', 40, 2200, '2026-12-23'],
      ['entrega', 40, 2200, '2026-12-28'],
    ].map(([key, percent, amount, due]) => ({
      key,
      percent,
      amount,
      due_date: due,
      paid: paid.includes(key),
      paid_at: paid.includes(key) ? '2026-12-22T09:00:00-03:00' : null,
    })),
  },
  ...extra,
});
const contact = stages => ({
  id: 1,
  custom_attributes: { rotta_payments: { freights: { f1: { stages } } } },
});

describe('rottaPayments', () => {
  it('reads money the way people type it', () => {
    expect(['1.100,50', 'R$ 2.000', '1100.5', '2200'].map(parseMoney)).toEqual([
      1100.5, 2000, 1100.5, 2200,
    ]);
    expect(['', 'abc', '-10', null].map(parseMoney)).toEqual([
      null,
      null,
      null,
      null,
    ]);
  });

  it('adds partial amounts and adjustments to the hub parcels', () => {
    const view = paymentView(
      contact({
        coleta: { received: 2000 },
        entrega: { adjust: { amount: -910, reason: 'mesa' } },
      }),
      freight(['sinal']),
      now
    );
    expect(view.total).toBe(4590);
    expect(view.received).toBe(3100);
    expect(view.remaining).toBe(1490);
    expect(view.next.key).toBe('coleta');
    expect(view.next.remaining).toBe(200);
    expect(paymentMark(view).text).toBe('1/3');
  });

  it('drops the different-total warning once the hub has the charged total', () => {
    const review = {
      reason: 'valor_diferente',
      message_id: 9,
      amount: 6264.02,
      at: '2026-12-15T10:00:00-03:00',
    };
    const saved = contact({ coleta: { review } });
    expect(paymentView(saved, freight(['sinal']), now).next.status).toBe(
      'review'
    );
    const fixed = contact({
      coleta: { review },
      entrega: { adjust: { amount: 764.02, reason: 'contrato' } },
    });
    expect(paymentView(fixed, freight(['sinal']), now).review).toBeNull();
    expect(reviewText(review)).toContain('diferente do total');
  });

  it('shows nothing before the contract is signed or without a value', () => {
    expect(
      paymentView({}, freight([], { docs: { contract: { state: 'sent' } } }))
    ).toBeNull();
    expect(paymentView({}, freight([], { payments: null }))).toBeNull();
    expect(paymentMark(null)).toBeNull();
  });

  it('gives the deposit one day before calling it late', () => {
    expect(paymentView({}, freight(), now).next.status).toBe('today');
    const later = new Date('2026-12-23T10:00:00-03:00');
    expect(paymentView({}, freight(), later).next.status).toBe('late');
    expect(dueText(paymentView({}, freight(), now).next, now)).toBe(
      'Contrato assinado ontem'
    );
  });

  it('warns about the day of the other parcels', () => {
    const view = paymentView({}, freight(['sinal']), now);
    expect(dueText(view.next, now)).toBe('Vence amanhã');
    expect(view.next.status).toBe('waiting');
    const day = new Date('2026-12-23T23:50:00-03:00');
    expect(paymentView({}, freight(['sinal']), day).next.status).toBe('today');
  });

  it('puts a payment to check first and never on a paid parcel', () => {
    const review = { reason: 'cliente_disse', message_id: 7 };
    const open = paymentView(contact({ sinal: { review } }), freight(), now);
    expect(paymentMark(open)).toMatchObject({ tone: 'review' });
    const paid = paymentView(
      contact({ sinal: { review } }),
      freight(['sinal']),
      now
    );
    expect(paid.review).toBeNull();
  });

  it('marks a client who paid everything', () => {
    const view = paymentView({}, freight(['sinal', 'coleta', 'entrega']), now);
    expect(paymentMark(view)).toMatchObject({ tone: 'paid', text: 'Pago' });
    expect(view.remaining).toBe(0);
  });

  it('prefers the active freight that still has something to receive', () => {
    const done = freight(['sinal', 'coleta', 'entrega'], { id: 'old' });
    expect(currentPaymentFreight([done, freight()]).id).toBe('f1');
    expect(currentPaymentFreight([done]).id).toBe('old');
    expect(currentPaymentFreight([])).toBeNull();
  });

  it('explains every line in plain words', () => {
    expect(reviewText({ reason: 'outro_recebedor', payee: 'JOSE' })).toBe(
      'O pagamento foi para outra pessoa: JOSE.'
    );
    expect(sourceText({ kind: 'comprovante', method: 'pix' })).toBe(
      'Comprovante lido pela IA, Pix'
    );
    expect(sourceText(null)).toBe('Marcado no hub');
    expect(
      logText({ kind: 'ajuste', stage: 'entrega', amount: -910, reason: 'x' })
    ).toBe('Parcela da entrega: desconto de R$ 910,00 (x)');
  });

  it('groups the closed clients by what they need', () => {
    const row = (id, item, stages = {}) => ({
      conversation_id: id,
      contact: {
        id,
        custom_attributes: {
          rotta_hub: { freights: [item] },
          rotta_payments: { freights: { f1: { stages } } },
        },
      },
    });
    const groups = groupOverview(
      [
        row(1, freight(['sinal', 'coleta', 'entrega'])),
        row(2, freight(['sinal'])),
        row(3, freight(), { sinal: { review: { reason: 'agendado' } } }),
        row(4, freight([], { docs: {} })),
      ],
      now
    );
    expect(groups.map(group => [group.key, group.rows.length])).toEqual([
      ['review', 1],
      ['waiting', 1],
      ['none', 1],
      ['paid', 1],
    ]);
    expect(groups[1].amount).toBe(2200);
  });
});
