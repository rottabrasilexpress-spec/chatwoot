import {
  changeLines,
  chosenAmount,
  parseBRL,
  parseChange,
  profileAmount,
  quoteDay,
  quoteTimeline,
} from '../rottaQuoteHistory';

const quote = (code, value, extra = {}) => ({
  code,
  at: '2026-12-10T15:00:00Z',
  value,
  transport_only: value,
  cubage: 10.4,
  items: [{ name: 'Sofá', quantity: 1 }],
  ...extra,
});

describe('chosenAmount', () => {
  const timeline = quoteTimeline([
    quote('B', 9900, { previous_code: 'A', at: '2026-12-20T15:00:00Z' }),
    quote('A', 9230.88, { transport_only: 8630.88 }),
  ]);

  it('is the contract, even without services and in an old quote', () => {
    expect(
      chosenAmount(timeline, { typed: 'R$ 8.630,88', contract: 8630.88 })
    ).toMatchObject({
      kind: 'contract',
      title: 'Valor contratado',
      value: 8630.88,
      code: 'A',
      price: 8630.88,
      detail: 'Só o transporte, sem os serviços',
      outdated: null,
    });
  });

  it('forgives the cents of the parcels', () => {
    expect(chosenAmount(timeline, { contract: 8630.86 }).code).toBe('A');
  });

  it('warns when the profile shows another amount than the contract', () => {
    expect(
      chosenAmount(timeline, { typed: 'R$ 9.900,00', contract: 8630.88 })
    ).toMatchObject({ value: 8630.88, code: 'A', outdated: 9900 });
  });

  it('is the amount of the profile while nothing is signed', () => {
    expect(chosenAmount(timeline, { typed: '9.230,88' })).toMatchObject({
      kind: 'profile',
      detail: 'Com os serviços',
      code: 'A',
    });
    expect(
      chosenAmount(timeline, { typed: '9.900', closed: true })
    ).toMatchObject({ kind: 'closed', code: 'B' });
  });

  it('is kept when it was agreed outside the quotes', () => {
    expect(chosenAmount(timeline, { typed: '8.000' })).toMatchObject({
      value: 8000,
      code: null,
      from: null,
    });
    expect(chosenAmount(timeline, { typed: '' })).toBeNull();
  });
});

describe('rottaQuoteHistory', () => {
  it('reads the amount however it was written', () => {
    expect(parseBRL('R$ 7.700,00')).toBe(7700);
    expect(parseBRL('7.700')).toBe(7700);
    expect(parseBRL('7700.5')).toBe(7700.5);
    expect(parseBRL('R$ 6.980,00 com 2 ajudantes')).toBe(6980);
    expect(parseBRL(6420)).toBe(6420);
    expect(parseBRL('a definir')).toBeNull();
    expect(parseBRL('')).toBeNull();
  });

  it('puts the changes in plain words', () => {
    expect(parseChange('➕ Incluiu: 2 Camas')).toEqual({
      type: 'in',
      text: '2 Camas',
    });
    expect(parseChange('🔄 Caixas: 10 → 18').text).toBe(
      'Caixas: de 10 para 18'
    );
    expect(parseChange('🗓️ Coleta: 05/01 → A combinar').text).toBe(
      'Dia da coleta: de 05/01 para A combinar'
    );
    expect(parseChange('🔧 Desmontar na origem: saiu 2× Armário')).toEqual({
      type: 'service-out',
      text: 'Sem desmontagem: 2× Armário',
    });
    expect(parseChange('🔩 Montar no destino: + 2× Cama').text).toBe(
      'Com montagem: 2× Cama'
    );
  });

  it('says when the quote was pasted by hand, without comparing it', () => {
    const [pasted, first] = quoteTimeline([
      quote('msg-9', 5000, { kind: 'pasted', transport_only: 4700 }),
      quote('A', 5600),
    ]);
    expect(pasted.title).toBe('Enviado à mão');
    expect(pasted.pasted).toBe(true);
    expect(pasted.outcome).toBeNull();
    expect(pasted.prices.map(price => price.value)).toEqual([5000, 4700]);
    expect(first.title).toBe('Primeiro orçamento');
    expect(profileAmount('R$ 4.700,00', [pasted, first]).known).toBe(true);
  });

  it('only calls it a change of place when the place changed', () => {
    expect(parseChange('📍 Destino: Natal, RN → Natal (RN)')).toBeNull();
    expect(
      parseChange('📍 Origem: Rua Um, 10 - Betim/MG → Betim/MG')
    ).toBeNull();
    expect(
      parseChange('📍 Origem: Betim/MG → Rua Um, 10 - Betim/MG').text
    ).toBe('Endereço da coleta completado: Rua Um, 10 - Betim/MG');
    expect(parseChange('📍 Destino: Recife (PE) → Jupi (PE)').text).toBe(
      'Entrega mudou de Recife (PE) para Jupi (PE)'
    );
    // Two stops that became one.
    expect(
      parseChange('📍 Origem: Betim/MG e Sorocaba/SP → Betim/MG').text
    ).toContain('Coleta mudou');
  });

  it('does not show the same boxes under another name as a change', () => {
    expect(
      changeLines([
        '➕ Incluiu: 25 Caixas (roupas, pratos)',
        '➖ Retirou: 25 Caixas/Sacos grandes',
      ])
    ).toEqual([]);
    expect(
      changeLines([
        '➕ Incluiu: 2 Caixas de som',
        '➖ Retirou: 2 Caixas/Sacos grandes',
      ])
    ).toHaveLength(2);
  });

  it('compares each recalculation with the quote it came from', () => {
    const [discount, recalculation, first] = quoteTimeline([
      quote('C', 5000, {
        kind: 'discount',
        previous_code: 'B',
        asked: 4500,
      }),
      quote('B', 5600, { kind: 'material', previous_code: 'A' }),
      quote('A', 5000),
    ]);
    expect(first).toMatchObject({ title: 'Primeiro orçamento', outcome: null });
    expect(recalculation).toMatchObject({ title: 'Recálculo' });
    expect(recalculation.outcome).toMatchObject({
      tone: 'up',
      text: 'Subiu R$ 600,00',
    });
    expect(discount).toMatchObject({
      title: 'Pedido de desconto',
      asked: 'R$ 4.500,00',
    });
    expect(discount.outcome.text).toBe('Baixou R$ 600,00');
  });

  it('says when the transport went up although the total went down', () => {
    const [now] = quoteTimeline([
      quote('B', 3800, { kind: 'material', previous_code: 'A' }),
      quote('A', 4390, { transport_only: 3290 }),
    ]);
    expect(now.outcome).toMatchObject({
      text: 'Baixou R$ 590,00',
      note: 'Só o transporte: subiu R$ 510,00',
    });
  });

  it('never compares two quotes that are not linked', () => {
    const [now] = quoteTimeline([quote('B', 9000), quote('A', 3000)]);
    expect(now).toMatchObject({ title: 'Novo orçamento', outcome: null });
  });

  it('shows both prices only when they are different', () => {
    const [two, one] = quoteTimeline([
      quote('B', 6420, { transport_only: 5820 }),
      quote('A', 5820),
    ]);
    expect(two.prices.map(price => price.label)).toEqual([
      'com os serviços',
      'só o transporte',
    ]);
    expect(one.prices).toEqual([{ value: 5820, label: '' }]);
  });

  it('knows whether the amount of the profile came from a quote', () => {
    const timeline = quoteTimeline([
      quote('A', 6420, { transport_only: 5820 }),
    ]);
    expect(profileAmount('R$ 5.820,00', timeline).known).toBe(true);
    expect(profileAmount('R$ 7.700,00', timeline)).toEqual({
      value: 7700,
      known: false,
    });
    expect(profileAmount('', timeline)).toEqual({ value: null, known: false });
  });

  it('writes the day in the time of Brasília', () => {
    expect(quoteDay('2026-12-23T01:30:00Z')).toBe('22/12 às 22:30');
    expect(quoteDay('x')).toBe('');
  });
});
