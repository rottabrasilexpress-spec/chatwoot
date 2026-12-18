import {
  assemblyPieces,
  assemblyVerdict,
  photoRequestText,
} from '../rottaAssembly';

describe('rottaAssembly', () => {
  it('reads the old AI sentences as Sim/Não', () => {
    expect(assemblyVerdict('❌ NÃO móveis já desmontados')).toEqual({
      mode: 'no',
      reason: 'móveis já desmontados',
    });
    expect(assemblyVerdict('Não precisa').mode).toBe('no');
    expect(assemblyVerdict('✅ SIM → painel de TV e guarda-roupa').mode).toBe(
      'yes'
    );
    expect(assemblyVerdict('').mode).toBe('');
    expect(assemblyVerdict('Nenhum').mode).toBe('no');
  });

  it('splits "SIM → a e b" into one piece per furniture', () => {
    expect(
      assemblyPieces('✅ SIM → painel de TV e guarda-roupa').map(p => p.line)
    ).toEqual(['Painel de TV', 'Guarda-roupa']);
    expect(assemblyPieces('❌ NÃO móveis já desmontados')).toEqual([]);
  });

  it('never splits inside parentheses', () => {
    expect(
      assemblyPieces('Guarda-roupa\nCama (pedido, ainda não orçado)').map(
        p => p.line
      )
    ).toEqual(['Guarda-roupa', 'Cama (pedido, ainda não orçado)']);
    expect(
      assemblyPieces('SIM → mesa (tampo de vidro, 6 lugares) e rack').map(
        p => p.line
      )
    ).toEqual(['Mesa (tampo de vidro, 6 lugares)', 'Rack']);
  });

  it('keeps the one-per-line list as it is', () => {
    expect(
      assemblyPieces('[2] Guarda-roupa 6 portas\nTorre (módulo cozinha)').map(
        p => p.line
      )
    ).toEqual(['[2] Guarda-roupa 6 portas', 'Torre (módulo cozinha)']);
  });

  it('writes the photo request with the first name', () => {
    expect(
      photoRequestText({
        clientName: 'Nayane Vieira',
        piece: 'Guarda-roupa',
        kind: 'assembly',
      })
    ).toBe(
      'Oi, Nayane! Pra gente organizar a montagem certinho, consegue me mandar uma foto deste móvel: Guarda-roupa? 📸'
    );
  });
});
