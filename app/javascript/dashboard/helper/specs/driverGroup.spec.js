import {
  TEAM,
  formatMoney,
  groupJob,
  groupLink,
  groupName,
  creatorFor,
  defaultWelcome,
  whatsappParts,
  normalizePhone,
  parseMoney,
  welcomeToTemplate,
  fillWelcome,
} from '../driverGroup';

const decodeLink = link => {
  const encoded = link
    .split('#rotta=')[1]
    .replace(/-/g, '+')
    .replace(/_/g, '/');
  const binary = atob(encoded);
  const bytes = Uint8Array.from(binary, char => char.charCodeAt(0));
  return JSON.parse(new TextDecoder().decode(bytes));
};

describe('driverGroup', () => {
  it('names the group like the team does', () => {
    expect(
      groupName({
        origin: 'João Pessoa/PB',
        destination: 'Palhoça/SC',
        value: '2700',
      })
    ).toBe('João Pessoa - PB ▶️ Palhoça - SC (R$2.700,00)');
  });

  it('reads the money however it was typed', () => {
    expect(parseMoney('2.700,00')).toBe(2700);
    expect(parseMoney('R$ 2.700,50')).toBe(2700.5);
    expect(parseMoney('2.700')).toBe(2700);
    expect(parseMoney('2700.5')).toBe(2700.5);
    expect(parseMoney('')).toBeNull();
    expect(formatMoney(12700)).toBe('R$12.700,00');
  });

  it('accepts numbers with 8 or 9 digits and adds the country code', () => {
    expect(normalizePhone('(48) 9172-1470')).toBe('554891721470');
    expect(normalizePhone('11 96592-7865')).toBe('5511965927865');
    expect(normalizePhone('123')).toBe('');
  });

  it('puts the driver, Kelvin and Caio in the group, never the client', () => {
    const job = groupJob({
      name: 'X',
      driverPhone: '48 99172-1470',
      driverName: 'DERMIR SOUZA',
      welcome: 'Oi',
    });
    expect(job.participants.map(person => person.phone)).toEqual([
      '5548991721470',
      ...TEAM.map(person => person.phone),
    ]);
    expect(job.participants[0].label).toBe('Motorista (Dermir)');
  });

  it('builds a link that carries the whole request, accents included', () => {
    const job = groupJob({
      name: 'São Paulo - SP ▶️ Irecê - BA (R$3.000,00)',
      driverPhone: '11999998888',
      welcome: 'Olá! 👋',
    });
    const link = groupLink(job);
    expect(link.startsWith('https://web.whatsapp.com/#rotta=')).toBe(true);
    expect(decodeLink(link)).toEqual(job);
  });

  it('says who created the group and who helps, for Kelvin and for Caio', () => {
    const route = { origin: 'Irecê/BA', destination: 'Diadema/SP' };
    const caio = defaultWelcome({ creator: 'Caio', ...route });
    expect(caio).toContain('Olá, meu amigo!');
    expect(caio).toContain('Aqui é o Caio');
    expect(caio).toContain('O Kelvin trabalha comigo');
    expect(caio).toContain('Irecê - BA ▶️ Diadema - SP');
    expect(caio).toContain('ClickSign');
    const kelvin = defaultWelcome({ creator: 'Kelvin', ...route });
    expect(kelvin).toContain('Aqui é o Kelvin');
    expect(kelvin).toContain('O Caio trabalha comigo');
    // One saved text serves both: the names are kept as tokens.
    const template = welcomeToTemplate(caio, { creator: 'Caio', ...route });
    expect(fillWelcome(template, { creator: 'Kelvin', ...route })).toBe(kelvin);
  });

  it('knows Kelvin and Caio by the login and does not guess the others', () => {
    expect(creatorFor('Caio Mazine')).toBe('Caio');
    expect(creatorFor('Kelvin')).toBe('Kelvin');
    expect(creatorFor('Capital Bridge')).toBe('');
    expect(creatorFor(undefined)).toBe('');
  });

  it('does not confuse a driver called Caio with our Caio', () => {
    const context = { creator: 'Kelvin', driverName: 'CAIO PEREIRA' };
    const template = welcomeToTemplate('Aqui é o Kelvin, com o Caio.', context);
    expect(template).toBe('Aqui é o {criador}, com o {parceiro}.');
  });

  it('shows bold as WhatsApp does', () => {
    expect(whatsappParts('Oi *Rotta* 2 * 3')).toEqual([
      { text: 'Oi ', bold: false },
      { text: 'Rotta', bold: true },
      { text: ' 2 * 3', bold: false },
    ]);
  });

  it('keeps an edited welcome as a template for the next groups', () => {
    const first = {
      driverName: 'DERMIR SOUZA',
      origin: 'João Pessoa/PB',
      destination: 'Palhoça/SC',
    };
    const edited =
      'Fala, Dermir! Frete João Pessoa - PB ▶️ Palhoça - SC. Dermirson não muda.';
    const template = welcomeToTemplate(edited, first);
    expect(template).toBe(
      'Fala, {motorista}! Frete {origem} ▶️ {destino}. Dermirson não muda.'
    );
    expect(
      fillWelcome(template, {
        driverName: 'ANA LIMA',
        origin: 'Irecê/BA',
        destination: 'Diadema/SP',
      })
    ).toBe('Fala, Ana! Frete Irecê - BA ▶️ Diadema - SP. Dermirson não muda.');
  });
});
