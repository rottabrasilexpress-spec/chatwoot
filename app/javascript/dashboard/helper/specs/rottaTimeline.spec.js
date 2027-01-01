import {
  calendarLeaf,
  noteFreight,
  noteIsPast,
  readTimelineNote,
} from '../rottaTimeline';

const one = (text, attributes, opened) =>
  readTimelineNote(text, attributes, opened)[0];

describe('readTimelineNote', () => {
  it('says how a contract was signed outside ClickSign, and who said so', () => {
    const gov = one(
      'Hub Rotta · Contrato assinado pelo cliente fora da ClickSign (GOV.BR), marcado por Ana Lima · frete ab12cd34'
    );
    expect([gov.state, gov.detail]).toEqual([
      'signed',
      'Pelo GOV.BR. Marcado por Ana Lima',
    ]);
    const other = one(
      'Hub Rotta · Contrato assinado pelo cliente fora da ClickSign (outro jeito)'
    );
    expect(other.detail).toBe(
      'Fora da ClickSign. Marcado por alguém da equipe'
    );
    expect(
      one('Hub Rotta · Contrato voltou a esperar a assinatura').state
    ).toBe('sent');
  });

  it.each([
    ['Contrato enviado para assinatura', 'contract', 'sent', 'wait'],
    ['Contrato reenviado para assinatura', 'contract', 'sent', 'wait'],
    ['Contrato assinado pelo cliente', 'contract', 'signed', 'done'],
    ['Contrato recusado pelo cliente', 'contract', 'refused', 'stop'],
    ['Contrato expirou sem assinatura', 'contract', 'expired', 'stop'],
    ['Falha ao enviar o contrato pelo ClickSign', 'contract', 'failed', 'stop'],
    ['Inventário cancelado no hub', 'inventory', 'canceled', 'off'],
    [
      'Inventário assinado pelo cliente e pelo motorista',
      'inventory',
      'signed',
      'done',
    ],
    [
      'Ordem de serviço enviada para assinatura',
      'service_order',
      'sent',
      'wait',
    ],
    ['Falha ao enviar a ordem de serviço', 'service_order', 'failed', 'stop'],
    [
      'Sinal pago · R$ 1.100,00 · comprovante lido pela IA',
      'payment',
      'paid',
      'done',
    ],
    ['Sinal voltou para pendente', 'payment', 'reopened', 'wait'],
    [
      'Parcela da coleta: entraram R$ 2.000,00, faltam R$ 900,00 · comprovante lido pela IA',
      'payment',
      'partial',
      'wait',
    ],
    ['Parcela da coleta a conferir (R$ 2.200,00)', 'payment', 'review', 'wait'],
    [
      'Valor do frete mudou: de R$ 5.000,00 para R$ 5.500,00',
      'payment',
      'total',
      'info',
    ],
    [
      'Novo transporte começado por Ana. O anterior continua guardado.',
      'move',
      'changed',
      'info',
    ],
    ['Novo transporte desfeito por Ana.', 'move', 'canceled', 'off'],
    [
      'Documentos arquivados por Ana para fazer de novo.',
      'redo',
      'canceled',
      'off',
    ],
    [
      'Motorista atualizado: a ordem de serviço foi para outro número',
      'driver',
      'changed',
      'info',
    ],
  ])('reads "%s" from the text alone', (text, subject, state, tone) => {
    const item = one(`Hub Rotta · ${text}`);
    expect(item).toMatchObject({ subject, state, tone });
    expect(`${item.title} ${item.detail}`).not.toMatch(
      /hub|clicksign|undefined|null|—/i
    );
  });

  it('puts the money and where it was found in the payment', () => {
    expect(
      one('Hub Rotta · Parcela da coleta paga · R$ 2.200,00 · marcado por Ana')
    ).toMatchObject({
      title: 'Parcela da coleta recebida',
      amount: 'R$ 2.200,00',
      detail: 'Marcado por Ana',
    });
    expect(
      one('Hub Rotta · Sinal a conferir', {
        rottaHub: { reason: 'cliente_disse', amount: 1100 },
      })
    ).toMatchObject({
      amount: 'R$ 1.100,00',
      detail: 'O cliente disse que pagou, mas falta o comprovante',
    });
  });

  it('says who is missing, until when and when it was signed', () => {
    expect(
      one('Hub Rotta · Inventário: motorista assinou, falta o cliente', {
        rottaHub: { doc: 'inventory', deadlineAt: '2026-12-25T18:00:00Z' },
      })
    ).toMatchObject({
      state: 'partial',
      title: 'Motorista assinou o inventário',
      detail: 'Falta o cliente, até 25/12',
    });
    expect(
      one('Hub Rotta · Contrato assinado pelo cliente', {
        rottaHub: {
          doc: 'contract',
          signers: [
            {
              role: 'customer',
              status: 'signed',
              signedAt: '2026-12-20T14:10:00Z',
            },
          ],
        },
      }).detail
    ).toBe('O cliente assinou em 20/12 às 11:10');
  });

  it('shows a link already opened', () => {
    expect(
      one('Hub Rotta · Contrato enviado para assinatura', {}, true)
    ).toMatchObject({
      state: 'viewed',
      detail: 'O link já foi aberto. Falta o cliente assinar',
    });
  });

  it('makes one card for each date, with what was said', () => {
    const cards = readTimelineNote(
      'Calendário · Coleta agora em 12/01/2027 a 14/01/2027 (antes 10/01/2027) · Entrega sem data · a IA leu na conversa, do cliente: “pode · ser dia 12”'
    );
    expect(cards).toHaveLength(2);
    expect(cards[0]).toMatchObject({
      subject: 'pickup',
      title: 'Coleta mudou para 12/01/2027 a 14/01/2027',
      detail: 'Antes era 10/01/2027',
    });
    expect(cards[1]).toMatchObject({
      subject: 'delivery',
      state: 'missing',
      quote: 'A IA leu do cliente: “pode · ser dia 12”',
    });
    expect(one('Calendário · Entrega feita em 16/01/2027')).toMatchObject({
      state: 'happened',
      day: '16/01/2027',
    });
  });

  it('keeps the freight apart from the text', () => {
    expect(
      one('Hub Rotta · Contrato cancelado no hub · frete FT-2')
    ).toMatchObject({ title: 'Contrato cancelado', freightCode: 'FT-2' });
  });

  it('keeps the words of a line it does not know', () => {
    expect(one('Hub Rotta · Algo novo aconteceu')).toMatchObject({
      subject: 'other',
      title: 'Algo novo aconteceu',
    });
    expect(one('Hub Rotta ·')).toMatchObject({ subject: 'other' });
  });

  it('leaves the ordinary activities alone', () => {
    [
      'Ana atribuiu a conversa para Bia',
      'Conversa foi resolvida por Ana',
      'Ana adicionou contrato-enviado',
      'Ana desligou a IA para este cliente',
      '',
      null,
    ].forEach(text => expect(readTimelineNote(text)).toEqual([]));
  });

  it('reads the lock and the contract without a date, which have no prefix', () => {
    expect(
      one('⚠️ Ana enviou mesmo com o alerta da trava · valor: “a” × “b”')
    ).toMatchObject({
      subject: 'guard',
      title: 'Ana enviou mesmo com o alerta',
    });
    expect(
      one(
        'Contrato assinado sem data de coleta no hub: informe a data em Clientes Fechados.'
      )
    ).toMatchObject({ subject: 'pickup', state: 'missing' });
  });
});

describe('noteIsPast', () => {
  const at = Date.parse('2026-12-20T12:00:00Z') / 1000;
  const freight = (doc, stages = []) => ({
    id: 'f1',
    code: 'FT-1',
    docs: { contract: doc },
    payments: { stages },
  });
  const sent = one('Hub Rotta · Contrato enviado para assinatura');

  it('stops asking for a signature that already came', () => {
    const past = doc =>
      noteIsPast(sent, { freight: freight(doc), note: {}, createdAt: at });
    expect(past({ state: 'sent', sent_at: '2026-12-20T11:59:00Z' })).toBe(
      false
    );
    expect(past({ state: 'signed' })).toBe(true);
    expect(past({ state: 'sent', sent_at: '2026-12-22T11:59:00Z' })).toBe(true);
    expect(noteIsPast(sent, {})).toBe(false);
  });

  it('stops asking to check a parcel that was paid', () => {
    const review = one('Hub Rotta · Sinal a conferir');
    const situation = paid => ({
      freight: freight({}, [{ key: 'sinal', paid }]),
    });
    expect(noteIsPast(review, situation(true))).toBe(true);
    expect(noteIsPast(review, situation(false))).toBe(false);
  });

  it('finds the freight by id, by code or because it is the only one', () => {
    const list = [freight({}), { id: 'f2', code: 'FT-2' }];
    expect(noteFreight('x', { freightId: 'f2' }, list).id).toBe('f2');
    expect(noteFreight('x · frete FT-1', {}, list).id).toBe('f1');
    expect(noteFreight('x', {}, list)).toBe(null);
    expect(noteFreight('x', {}, [list[0]]).id).toBe('f1');
  });
});

it('reads the day of the calendar leaf', () => {
  expect(calendarLeaf('12/01/2027 a 14/01/2027')).toEqual({
    number: '12',
    month: 'jan',
  });
  expect(calendarLeaf('')).toBe(null);
});
