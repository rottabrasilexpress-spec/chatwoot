import {
  TEAM,
  formatMoney,
  groupJob,
  groupLink,
  groupName,
  defaultWelcome,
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

  it('writes a welcome with the driver first name and the route', () => {
    const text = defaultWelcome({
      driverName: 'ADEMIR DA SILVA',
      origin: 'Irecê/BA',
      destination: 'Diadema/SP',
    });
    expect(text).toContain('Olá, Ademir!');
    expect(text).toContain('Irecê - BA ▶️ Diadema - SP');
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
