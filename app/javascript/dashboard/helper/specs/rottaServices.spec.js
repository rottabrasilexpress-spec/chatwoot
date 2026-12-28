import {
  applyService,
  hasServices,
  pieceProblem,
  servicePieces,
  servicesInWords,
  toContract,
} from '../rottaServices';

const values = {
  helpers_origin: 2,
  helpers_destination: 1,
  disassembly_items: '• [2] Guarda-roupa\n• Cama (casal)',
  assembly_items: 'Não precisa',
};

describe('rottaServices', () => {
  it('reads each piece with its quantity', () => {
    expect(
      servicePieces(values.disassembly_items).map(item => [
        item.quantity,
        item.name,
      ])
    ).toEqual([
      [2, 'Guarda-roupa'],
      [1, 'Cama (casal)'],
    ]);
    expect(servicePieces(values.assembly_items)).toEqual([]);
  });

  it('takes out one, puts in one and changes one', () => {
    const key = 'disassembly_items';
    expect(applyService(values, { kind: 'remove', key, index: 0 })).toEqual({
      [key]: '• Cama (casal)',
    });
    expect(
      applyService(
        values,
        { kind: 'add', key: 'assembly_items' },
        { name: ' • Rack  da sala ', quantity: 3 }
      )
    ).toEqual({ assembly_items: '• [3] Rack da sala' });
    expect(
      applyService(
        values,
        { kind: 'edit', key, index: 0 },
        { name: 'Guarda-roupa', quantity: 1 }
      )
    ).toEqual({ [key]: '• Guarda-roupa\n• Cama (casal)' });
  });

  it('says "Não precisa" when nothing is left', () => {
    const one = { disassembly_items: '• Cama' };
    const ask = { kind: 'remove', key: 'disassembly_items', index: 0 };
    expect(applyService(one, ask)).toEqual({
      disassembly_items: 'Não precisa',
    });
  });

  it('leaves the client with no service at all', () => {
    const next = applyService(values, { kind: 'clear' });
    expect(next).toEqual({
      helpers_origin: 0,
      helpers_destination: 0,
      disassembly_items: 'Não precisa',
      assembly_items: 'Não precisa',
    });
    expect(hasServices(values)).toBe(true);
    expect(hasServices(next)).toBe(false);
    expect(servicesInWords(next)).toEqual([]);
  });

  it('refuses an empty, a repeated and a contradictory name', () => {
    const list = values.disassembly_items;
    expect(pieceProblem(list, ' ')).toBe('empty');
    expect(pieceProblem(list, 'guarda-roupa')).toBe('repeated');
    expect(pieceProblem(list, 'guarda-roupa', 0)).toBe('');
    expect(pieceProblem(list, 'não precisa')).toBe('name');
  });

  it('is an empty list in the contract', () => {
    expect(toContract('assembly_items', 'Não precisa')).toBe('');
    expect(toContract('helpers_origin', '2')).toBe(2);
  });
});
