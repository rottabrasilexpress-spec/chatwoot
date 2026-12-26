import {
  addressWithoutNumber,
  driverOfferText,
  helpersLine,
  pickupText,
  pickupWindow,
} from '../rottaDriverOffer';

const today = '2026-12-25';
const window = (moveDate, collectionWindow = '', schedule = null) => {
  const found = pickupWindow({ schedule, moveDate, collectionWindow }, today);
  return found && [found.start, found.end];
};

describe('addressWithoutNumber', () => {
  it.each([
    [
      'Rua das Flores, 334, Vila Nova, Santos/SP, CEP 00000-000',
      'Rua das Flores, Vila Nova, Santos/SP',
    ],
    [
      'Rua do exemplo 25, bairro novo ap404, Cidade Azul-PB',
      'Rua do exemplo, bairro novo, Cidade Azul-PB',
    ],
    [
      'Rua do modelo200, bl 9B AP 707, centro, cidade verde - SC Cep- 00000-000',
      'Rua do modelo, centro, cidade verde - SC',
    ],
    [
      'Cidade Azul-PI\nBairro: Teste\nRua: Padre Exemplo\nNúmero 501\nCEP: 00000000',
      'Cidade Azul-PI, Teste, Rua Padre Exemplo',
    ],
    [
      'Rua:Avenida Modelo,n° 501, Bloco 07 Apto 202 - Residencial Teste\nBairro: Jardim Novo \nCidade: Santos\nEstado: São Paulo\nCep: 00000-000',
      'Avenida Modelo, Residencial Teste, Jardim Novo, Santos, São Paulo',
    ],
    ['Rua K12, 300, apt 808, bloco Azul, Cidade Verde, GO', /^Rua K12, /],
    [
      'Rua das Acácias, 7-2, Bairro Novo, Cidade Azul/BA',
      'Rua das Acácias, Bairro Novo, Cidade Azul/BA',
    ],
    [
      'Rua B 31 44, Vila Teste, Cidade Azul/MS',
      'Rua B, Vila Teste, Cidade Azul/MS',
    ],
    ['Rua Exemplo N250 Apto:808', 'Rua Exemplo'],
    [
      'Rua Modelo 505 Bairro Novo Santos sp 00000000',
      'Rua Modelo Bairro Novo Santos sp',
    ],
    [
      'Rua Exemplo 505 Condominio Teste LT 99. Cep 00000-000. Cidade: Santos /SP.',
      /^Rua Exemplo Condominio Teste, Santos/,
    ],
    [
      'Rua Modelo 3000, Condomínio Teste, casa 9, Cidade Azul/SC',
      'Rua Modelo, Condomínio Teste, Cidade Azul/SC',
    ],
    ['Rua 15 de Novembro, 200, Centro', 'Rua 15 de Novembro, Centro'],
    ['Avenida 9 de Julho 1000, São Paulo', 'Avenida 9 de Julho, São Paulo'],
    ['Rua 7, 45, Centro (portão azul, 11 99999-9999)', 'Rua 7, Centro'],
    ['Rua do Sol, s/n, Centro', 'Rua do Sol, Centro'],
    ['Av. Dr. Lima, 200, apto 12, Curitiba, PR', 'Av. Dr. Lima, Curitiba, PR'],
    ['Rua Casa Branca, 12, Centro', 'Rua Casa Branca, Centro'],
    ['', ''],
  ])('%s', (address, expected) => {
    const got = addressWithoutNumber(address);
    if (expected instanceof RegExp) expect(got).toMatch(expected);
    else expect(got).toBe(expected);
  });
});

describe('pickupWindow', () => {
  it.each([
    [
      '28/12/2026',
      'sem flexibilidade, só no dia 28/12',
      '2026-12-28',
      '2026-12-28',
    ],
    ['29/12', 'janela de coleta do dia 27 ao 31', '2026-12-27', '2026-12-31'],
    ['30/12/2026', 'coleta entre 29 e 31/12', '2026-12-29', '2026-12-31'],
    [
      '04/01/2027',
      'Janela do dia 02 ao 06, com coleta prevista para 04/01/2027',
      '2027-01-02',
      '2027-01-06',
    ],
    [
      '04/01/2027 a 15/01/2027',
      'coleta entre 04 e 15 de janeiro, qualquer dia',
      '2027-01-04',
      '2027-01-15',
    ],
    [
      '05/01/2027',
      'Coleta no dia 05/01/2027, com flexibilidade para o dia 06/01/2027 em caso de imprevisto.',
      '2027-01-05',
      '2027-01-06',
    ],
    ['05/01', 'coleta entre 05/01 até 15/01', '2027-01-05', '2027-01-15'],
    ['', 'entre 28/12 e 04/01/2027', '2026-12-28', '2027-01-04'],
    // The delivery is not a window of the pickup.
    [
      '22/12/2026',
      'Coletado em 22/12/2026. Entrega entre 26 e 28/12',
      '2026-12-22',
      '2026-12-22',
    ],
    // A window that leaves the agreed day out says something else.
    ['10/01/2027', 'coleta entre 15 e 20/01', '2027-01-10', '2027-01-10'],
  ])('%s | %s', (date, text, start, end) => {
    expect(window(date, text)).toEqual([start, end]);
  });

  it('uses the dates agreed in the chat before the profile', () => {
    expect(
      window('10/01', '', { starts_on: '2027-01-03', ends_on: '2027-01-05' })
    ).toEqual(['2027-01-03', '2027-01-05']);
    expect(window('10/01', '', { starts_on: '2027-01-03' })).toEqual([
      '2027-01-03',
      '2027-01-03',
    ]);
  });

  it('finds nothing where there is no date', () => {
    expect(window('a combinar', 'qualquer dia')).toBeNull();
    expect(pickupText(null)).toBe('a combinar');
  });

  it('says a window as from one day to the other', () => {
    expect(pickupText({ start: '2026-12-29', end: '2027-01-02' }, today)).toBe(
      'a partir do dia 29/12 até o dia 02/01'
    );
    expect(pickupText({ start: '2026-12-29', end: '2026-12-29' }, today)).toBe(
      'dia 29/12'
    );
  });
});

describe('driverOfferText', () => {
  const offer = {
    origin: 'São Vicente/SP',
    destination: 'Aracaju/SE',
    originAddress: 'Rua das Flores, 334, Centro, São Vicente/SP',
    destinationAddress: 'Avenida Beira Mar, 1200, Aracaju/SE',
    window: { start: '2026-12-28', end: '2026-12-30' },
    value: '4500',
    cubage: 16.4,
    items: '• [02] Cadeira\n[01] Geladeira',
    helpersOrigin: 2,
    helpersDestination: 2,
    today,
  };

  it('has the route, the window, the value, the cubage and the list', () => {
    const text = driverOfferText(offer);
    expect(text).toContain('de *São Vicente - SP* para *Aracaju - SE*');
    expect(text).toContain('a partir do dia 28/12 até o dia 30/12');
    expect(text).toContain('R$ 4.500,00');
    expect(text).toContain('16,4 m³');
    expect(text).toContain('• [02] Cadeira\n• [01] Geladeira');
    expect(text).toContain(
      '2 ajudantes na coleta e 2 ajudantes na entrega, por nossa conta'
    );
    expect(text).not.toMatch(/Flores|Beira|[—–]/);
  });

  it('shows the addresses only when asked, without the number', () => {
    const text = driverOfferText({ ...offer, showAddresses: true });
    expect(text).toContain('Rua das Flores, Centro, São Vicente/SP');
    expect(text).toContain('Avenida Beira Mar, Aracaju/SE');
    expect(text).not.toMatch(/334|1200/);
  });

  it('says the freight is available, a simple move and an estimated cubage', () => {
    const text = driverOfferText(offer);
    expect(text).toMatch(
      /^Fala, meu amigo! Tudo certinho\?\n\nTenho um frete disponível\./
    );
    expect(text).toContain('É uma mudança simples, de *São Vicente - SP*');
    expect(text).toContain('*Cubagem estimada:* 16,4 m³');
  });

  it.each([
    [1, 0, 'Aí não precisa contratar ninguém.'],
    [1, 1, 'Aí não precisa contratar ninguém.'],
    [2, 2, 'Aí só contrata mais 1 na coleta e mais 1 na entrega.'],
    [
      1,
      2,
      'Aí na coleta não precisa contratar ninguém e na entrega só contrata mais 1.',
    ],
    [0, 3, 'Aí só contrata mais 2.'],
  ])(
    'offers two prices with %i + %i helpers',
    (origin, destination, himself) => {
      const text = driverOfferText({
        ...offer,
        helpersOrigin: origin,
        helpersDestination: destination,
        offerHelpers: true,
        valueWithHelpers: '5300',
      });
      expect(text).toContain('*Somente o transporte: R$ 4.500,00*');
      expect(text).toMatch(/\*Transporte mais ajudantes?: R\$ 5\.300,00\*/);
      expect(text).toContain('Esse valor já é o total');
      expect(text).toContain(helpersLine(origin, destination));
      expect(text).toMatch(/fazer a vez d(o|e um) ajudante/);
      expect(text).toContain(himself);
      // One price per option, never a third one above them.
      expect(text).not.toContain('*Valor:*');
    }
  );

  it('only the transport leaves the helpers out', () => {
    const text = driverOfferText({
      ...offer,
      offerHelpers: true,
      transportOnly: true,
    });
    expect(text).toContain('livre de carga e descarga');
    expect(text).toContain('*Valor:* R$ 4.500,00');
    expect(text).not.toMatch(/ajudante|🚚/);
  });

  it('says what is still open', () => {
    const text = driverOfferText({
      ...offer,
      value: '',
      window: null,
      helpersOrigin: 0,
      helpersDestination: 0,
    });
    expect(text).toContain('*Valor:* a combinar');
    expect(text).toContain('*Coleta:* a combinar');
    expect(text).not.toContain('ajudante');
  });

  it('never carries what only the team sees', () => {
    const inside = {
      budget_value: 'R$ 9.230,88',
      signedTotal: 9230.88,
      services: 'montar 2 móveis',
      margin: '51%',
      client: 'Marina Teste',
    };
    const text = driverOfferText({ ...offer, ...inside });
    expect(text).toBe(driverOfferText(offer));
    expect(text).not.toMatch(/9\.?230|montar|51%|Marina/);
  });

  it('takes the number off an address typed as the city', () => {
    const text = driverOfferText({
      ...offer,
      origin: 'rua do sol, 777, apto 15, jardim teste, santos/sp',
      destination: 'Rua Sem Cidade 512',
    });
    expect(text).not.toMatch(/777|512|15/);
  });

  it('counts one helper as one', () => {
    expect(helpersLine(1, 2)).toBe(
      '1 ajudante na coleta e 2 ajudantes na entrega'
    );
  });
});
