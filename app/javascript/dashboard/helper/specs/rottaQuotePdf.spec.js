import {
  clientServices,
  quotePdfName,
  quotePdfOf,
  realName,
} from '../rottaQuotePdf';

const WHOLE = `*ORÇAMENTO FINAL - ROTTA BRASIL EXPRESS*
👤 *CLIENTE:* Marina Teste
📍 *ORIGEM: Santos (SP)*
📍 *DESTINO: Vitória (ES)*
🗓️ *COLETA: 04/01/2027*
🚚 *MODALIDADE:* Aproveitamento Logístico
│    INVESTIMENTO      │
🚚 *OPÇÃO 1: TRANSPORTE + SERVIÇOS*
(Inclui: Transporte, Ajudantes (2))
*Valor:* ✅ *R$ 1.671,32*
🚚 *OPÇÃO 2: SOMENTE TRANSPORTE*
(O cliente se responsabiliza por: carga e descarga)
*Valor:* ✅ *R$ 1.371,32*
💳 Parcelamos em até 12x no cartão de crédito
│      SERVIÇOS        │
👷 *AJUDANTES:* ✅ Incluso | TOTAL: [2] | ORIGEM: [1] | DESTINO: [1]
🛠️ *MONTAGEM/DESMONTAGEM:* ❌ Não contratado
│      INVENTÁRIO      │
• [01] TV
• [30] Caixas/Sacos grandes`;

const first = {
  code: 'A',
  at: '2026-12-10T15:00:00Z',
  value: 1671.32,
  transport_only: 1371.32,
  origin: 'Santos/SP',
  destination: 'Vitória/ES',
  collection_date: '04/01/2027',
  items: [{ name: 'TV', quantity: 1 }],
  services: ['Ajudantes: 2 (1 origem, 1 destino)'],
  text: WHOLE,
};
const recalculated = {
  code: 'B',
  previous_code: 'A',
  kind: 'material',
  at: '2026-12-22T15:00:00Z',
  value: 2957.99,
  transport_only: 2257.99,
  origin: 'Santos/SP',
  destination: 'Vitória/ES',
  collection_date: '04/01/2027',
  items: [
    { name: 'TV', quantity: 1 },
    { name: 'Arca tipo baú', quantity: 1 },
    { name: 'Caixas/Sacos grandes', quantity: 19 },
  ],
  services: [
    'Ajudantes: 2 (1 origem, 1 destino)',
    'Montagem 1 × Guarda-roupa (grande)',
    '🪜 Escada na origem: 3º andar, de escada (sem elevador) · a tabela não cobra; referência R$ 225',
    '🧮 Montagem/desmontagem: 6 operações × R$ 400 = R$ 2.400',
    '🚨 CONFERIR MONTAGEM ANTES DE APROVAR: O pré-orçamento pede montagem',
  ],
};
const history = [recalculated, first];
const profile = {
  client: 'Marina 🌸',
  origin: 'Santos',
  destination: 'Vitória',
};
const now = new Date('2026-12-24T15:00:00Z');
const values = sheet => sheet.data.options.map(option => option.value);

describe('rottaQuotePdf', () => {
  it('never prints "Não informado" as the name of the client', () => {
    const nameless = {
      ...first,
      text: WHOLE.replace('Marina Teste', 'Não informado'),
    };
    ['A', 'B'].forEach(code => {
      const sheet = quotePdfOf(code, [recalculated, nameless], profile, now);
      expect(sheet.data.client).toBe('Marina');
      expect(sheet.missing).toEqual([]);
      const unknown = quotePdfOf(
        code,
        [recalculated, nameless],
        { ...profile, client: '.' },
        now
      );
      expect(unknown.data.client).toBe('');
      expect(unknown.missing).toContain('client');
    });
    expect(realName('Zoë Müller 🌸')).toBe('Zoë Müller');
    expect(realName('5511999990000')).toBe('');
  });

  it('reads a whole quote from what the client received', () => {
    const sheet = quotePdfOf('A', history, profile, now);
    expect(sheet.data.client).toBe('Marina Teste');
    expect(values(sheet)).toEqual([1671.32, 1371.32]);
    expect(sheet.data.items.map(item => item.qty)).toEqual([1, 30]);
    expect(sheet.missing).toEqual([]);
  });

  it('writes a recalculation with its own amount and list', () => {
    const sheet = quotePdfOf('B', history, profile, now);
    expect(values(sheet)).toEqual([2957.99, 2257.99]);
    expect(sheet.data.updated).toBe(true);
    expect(sheet.data.client).toBe('Marina Teste');
    expect(sheet.data.modality).toBe('Aproveitamento Logístico');
    expect(sheet.data.collection).toBe('04/01/2027');
    expect(sheet.data.items).toHaveLength(3);
    expect(sheet.data.options[1].detail).toBe(
      'Carga, descarga e montagem dos móveis por conta do cliente'
    );
    expect(sheet.data.services.map(({ name, total }) => [name, total])).toEqual(
      [
        ['Ajudantes', 2],
        ['Montagem/desmontagem', 1],
      ]
    );
  });

  it('never prints the notes the calculator writes for the team', () => {
    const printed = JSON.stringify(quotePdfOf('B', history, profile, now));
    [
      /tabela/i,
      /CONFERIR/i,
      /referência/i,
      /operaç/i,
      /andar/i,
      /R\$ ?400/,
    ].forEach(note => expect(printed).not.toMatch(note));
  });

  it('does not count the same furniture twice', () => {
    expect(
      clientServices([
        'Desmontagem 1 × Guarda-roupa (grande)',
        'Montagem 1 × Guarda-roupa (grande)',
        '🔧 Desmontar na origem (3): Guarda-roupa grande, 2× Cômoda',
        '🔩 Montar no destino (3): Guarda-roupa grande, 2× Cômoda',
      ])
    ).toEqual({
      helpersOrigin: 0,
      helpersDestination: 0,
      takeApart: 3,
      putTogether: 3,
    });
  });

  it('writes the sheet again when the message shows another amount', () => {
    const changed = { ...first, value: 1900, transport_only: 1900 };
    const sheet = quotePdfOf('A', [changed], profile, now);
    expect(values(sheet)).toEqual([1900]);
    expect(sheet.data.options[0].name).toBe('Transporte + serviços');
  });

  it('has a single price when nothing but the transport was asked', () => {
    const plain = {
      ...recalculated,
      previous_code: null,
      value: 3800,
      transport_only: 3800,
      services: [],
    };
    const sheet = quotePdfOf('B', [plain], profile, now);
    expect(sheet.data.options).toHaveLength(1);
    expect(sheet.data.options[0].name).toBe('Transporte');
    expect(sheet.data.services).toEqual([]);
  });

  it('says what is missing instead of making it up', () => {
    const pasted = { code: 'C', kind: 'pasted', at: first.at, value: 4890 };
    expect(quotePdfOf('C', [pasted], {}, now).missing).toEqual([
      'client',
      'route',
    ]);
    expect(quotePdfOf('C', [pasted], profile, now)).toMatchObject({
      missing: [],
      withoutItems: true,
    });
  });

  it('knows a quote whose seven days are over', () => {
    expect(quotePdfOf('B', history, profile, now).expiredAt).toBeNull();
    expect(quotePdfOf('A', history, profile, now).expiredAt).toEqual(
      new Date('2026-12-17T15:00:00Z')
    );
  });

  it('puts the day in the name of the file', () => {
    expect(quotePdfName('Orcamento-Rotta-Marina.pdf', new Date(first.at))).toBe(
      'Orcamento-Rotta-Marina-10-12.pdf'
    );
  });
});
