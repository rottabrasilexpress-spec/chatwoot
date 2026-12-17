import { cleanAddress, embedLink } from '../rottaRouteMap';

describe('cleanAddress', () => {
  it('drops the CEP and the dot after the house number', () => {
    expect(
      cleanAddress(
        'Rua São Caetano, 334. Vila Bela Vista - Itatiba/SP. Cep: 13256-050'
      )
    ).toBe('Rua São Caetano, 334, Vila Bela Vista - Itatiba/SP');
    expect(
      cleanAddress(
        'Rua Doutor Paulo Sérgio Reis, 1622. Interlagos- Vila Velha/ES - CEP: 29129-663'
      )
    ).toBe('Rua Doutor Paulo Sérgio Reis, 1622, Interlagos - Vila Velha/ES');
  });

  it('keeps plain addresses and cities as they are', () => {
    expect(cleanAddress('Av. Paulista, 1000 - São Paulo/SP')).toBe(
      'Av. Paulista, 1000 - São Paulo/SP'
    );
    expect(cleanAddress('Sorocaba - SP')).toBe('Sorocaba - SP');
    expect(cleanAddress('')).toBe('');
  });
});

describe('embedLink', () => {
  it('accepts coordinates for both ends', () => {
    expect(embedLink('-23.000000,-46.800000', '-20.400000,-40.300000')).toBe(
      'https://www.google.com/maps?saddr=-23.000000%2C-46.800000&daddr=-20.400000%2C-40.300000&hl=pt-BR&output=embed'
    );
  });
});
