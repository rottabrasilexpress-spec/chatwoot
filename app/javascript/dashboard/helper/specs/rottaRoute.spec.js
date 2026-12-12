import { describe, expect, it } from 'vitest';
import { moveStops, shortPlace } from '../rottaRoute';

describe('shortPlace', () => {
  it.each([
    // How the team and the clients really write it.
    ['São Luís, MA', 'São Luís - MA'],
    ['Penha de França, São Paulo/SP', 'São Paulo - SP'],
    ['Limeira/SP', 'Limeira - SP'],
    [
      'av das américas 99, bloco 2, apto 1206, barra da tijuca, rio de janeiro, RJ',
      'Rio de Janeiro - RJ',
    ],
    ['rua são pedro, 36, centro, muriaé - MG', 'Muriaé - MG'],
    ['Rolândia, PR, 86600-000, Brasil', 'Rolândia - PR'],
    ['Santo André, SP, Brasil', 'Santo André - SP'],
    ['João Pessoa (PB)', 'João Pessoa - PB'],
    ['Rua 1, 20, da Boa Esperança, Uberaba - MG, 38017-400', 'Uberaba - MG'],
    ['Jardim 2A Etapa, Anápolis - GO, 75070-425', 'Anápolis - GO'],
    ['Rua Azzari, 129, Casa 01, Curitiba/PR', 'Curitiba - PR'],
    ['Rua Branco, 21026, Novo Horizonte, Cacoal/RO', 'Cacoal - RO'],
    ['Caraguatatuba bairro Indaiá', 'Caraguatatuba'],
    [
      'Rua Ona, Ribeirão das Neves MG -Cep 33.821-008',
      'Ribeirão das Neves - MG',
    ],
    [
      'Rua X 12, Balneário Arroio do Silva SC- cep 88.914-000',
      'Balneário Arroio do Silva - SC',
    ],
    ['Pinhais/PR (Rua Rui Barbosa 355)', 'Pinhais - PR'],
    [
      'Rua A 10 loteamento jardim Europa CEP 88345805 Camboriú',
      'Camboriú - SC',
    ],
    ['Taubaté - SP, Brasil', 'Taubaté - SP'],
    // The user's own examples.
    ['Minas Gerais', 'Minas Gerais - MG'],
    ['MG', 'Minas Gerais - MG'],
    ['Joinville SC', 'Joinville - SC'],
    ['uibai ba', 'Uibai - BA'],
    ['Uibai - BA', 'Uibai - BA'],
    // State written in full, capitals that share a name, state first.
    ['Joinville, Santa Catarina', 'Joinville - SC'],
    ['Campinas, São Paulo', 'Campinas - SP'],
    ['São Paulo', 'São Paulo - SP'],
    ['Rua Augusta, 900, Consolação, São Paulo', 'São Paulo - SP'],
    ['Brasília', 'Brasília - DF'],
    ['SQNW 305, Bloco A, Brasília - DF', 'Brasília - DF'],
    ['SP - Campinas', 'Campinas - SP'],
    ['São José dos Campos-SP', 'São José dos Campos - SP'],
    ['Mogi-Guaçu/SP', 'Mogi-Guaçu - SP'],
    ['Rua das Flores, 10, Centro, Joinville, 89201-000', 'Joinville - SC'],
    ['Porto Velho, RO', 'Porto Velho - RO'],
    ['Vitória do Mearim', 'Vitória do Mearim'],
    ['', ''],
    [null, ''],
  ])('%s → %s', (value, expected) => {
    expect(shortPlace(value)).toBe(expected);
  });
});

describe('moveStops', () => {
  it('joins each place with its own date', () => {
    const year = new Date().getFullYear();
    const stops = moveStops({
      contact: {
        custom_attributes: {
          rotta_move_profile: { origin: 'João Pessoa (PB)', destination: '' },
        },
      },
      schedule: { starts_on: `${year}-12-15`, ends_on: `${year}-12-17` },
    });
    expect(stops).toEqual([
      {
        key: 'pickup',
        place: 'João Pessoa\u00a0-\u00a0PB',
        date: `15/12/${year} até 17/12`,
        shortDate: '15/12 até 17/12',
      },
      { key: 'delivery', place: '', date: '', shortDate: '' },
    ]);
  });

  it('keeps the year of another year and reads the date from an old name', () => {
    const [pickup] = moveStops({ contact: {}, name: 'Ana 05/01/2031' });
    expect(pickup.shortDate).toBe('05/01/2031');
  });
});
