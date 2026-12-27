import { canceledView, cancelMessage } from '../moveCancel';
import {
  currentPaymentFreight,
  groupOverview,
  paymentView,
} from '../rottaPayments';
import { hubFreightClosed, profileFreights } from '../rottaHubTrail';
import { readTimelineNote } from '../rottaTimeline';

const stages = [
  { key: 'sinal', percent: 20, amount: 1000, paid: true },
  { key: 'coleta', percent: 40, amount: 2000, paid: false },
  { key: 'entrega', percent: 40, amount: 2000, paid: false },
];
const freight = (cancellation, extra = {}) => ({
  id: 'a',
  status: cancellation ? 'canceled' : 'active',
  collection_date: '2027-02-20',
  docs: { contract: { state: 'signed', signers: [] } },
  payments: { total: 5000, stages },
  ...(cancellation ? { cancellation } : {}),
  ...extra,
});
const decision = extra => ({
  at: '2026-12-27T23:01:44.444Z',
  by: 'Kelvin',
  reason: 'preco',
  money: 'refund',
  amount: 1000,
  refunded_on: null,
  ...extra,
});
const contact = freights => ({
  custom_attributes: { rotta_hub: { freights } },
});

describe('Cliente desistiu', () => {
  it('sai das cobranças e do perfil', () => {
    const gone = freight(decision());
    expect(paymentView(contact([gone]), gone)).toBeNull();
    expect(currentPaymentFreight([gone])).toBeNull();
    expect(profileFreights(contact([gone]))).toEqual([]);
    expect(hubFreightClosed(gone)).toBe(false);
    expect(hubFreightClosed(freight())).toBe(true);
  });

  it('aparece em Falta devolver até a devolução ser anotada', () => {
    const groups = list =>
      groupOverview([{ contact: contact(list) }]).map(group => [
        group.key,
        group.amount,
      ]);
    expect(groups([freight(decision())])).toEqual([['refund', 1000]]);
    expect(groups([freight(decision({ refunded_on: '2026-12-27' }))])).toEqual([
      ['canceled', 0],
    ]);
    const other = freight(null, { id: 'b' });
    expect(groups([other, freight(decision())])[0][0]).not.toBe('refund');
  });

  it('diz como ficou o dinheiro', () => {
    const money = extra => canceledView(freight(decision(extra))).money;
    expect(money()).toMatch(/^Falta devolver R\$\s1\.000,00\.$/);
    expect(money({ refunded_on: '2026-12-27' })).toMatch(/27\/12\/2026/);
    expect(money({ money: 'keep' })).toMatch(/fica com a empresa/);
    expect(money({ money: null, amount: 0 })).toMatch(/não tinha pago/);
    expect(canceledView(freight())).toBeNull();
  });

  it('a mensagem muda com o dinheiro e não tem travessão', () => {
    const text = extra => cancelMessage(freight(decision(extra)), 'Ana');
    expect(text()).toContain('chave Pix');
    expect(text({ refunded_on: '2026-12-27' })).toContain('já foi feita');
    expect(text({ money: 'keep' })).toContain('cláusula 8');
    expect(text({ reason: 'empresa' })).toContain('Desculpa');
    expect(text({ money: null, amount: 0 })).not.toMatch(/Pix|R\$/);
    [{}, { money: 'keep' }, { reason: 'empresa' }].forEach(extra =>
      expect(text(extra)).not.toMatch(/[—–→]/)
    );
  });

  it('vira um aviso próprio na conversa', () => {
    const [gone] = readTimelineNote(
      'Hub Rotta · Cliente desistiu · achou caro · falta devolver R$ 1.000,00',
      { rottaHub: { doc: 'move', state: 'canceled', freightId: 'a' } }
    );
    expect(gone).toMatchObject({
      subject: 'move',
      state: 'canceled',
      title: 'Cliente desistiu da mudança',
      detail: 'Achou caro. Falta devolver R$ 1.000,00',
    });
    const [back] = readTimelineNote(
      'Hub Rotta · Frete reativado: a mudança voltou',
      { rottaHub: { doc: 'move' } }
    );
    expect(back.title).toBe('Frete reativado');
  });
});
