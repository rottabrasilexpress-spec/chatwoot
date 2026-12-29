import {
  changedKeys,
  fieldsFor,
  formValues,
  formatMoney,
  groupsFor,
  holdsBack,
  isoDay,
  stepIndex,
  valuesToSave,
} from './docFields';

const record = {
  name: 'Marina Teste',
  document: '52998224725',
  phone: '5511965927865',
  originAddress: 'Rua A, 1',
  destinationAddress: 'Rua B, 2',
  collectionDate: '2027-02-10',
  deliveryDate: '2027-02-20',
  freightValue: 'R$ 4.500,00',
  inventoryRaw: '• 1 geladeira',
  driverName: 'Joao Teste',
  driverPhone: '11991262866',
  driverValidity: '01/01/2030',
  driverCost: 'R$ 3.000,00',
};
const held = (type, change = {}) =>
  holdsBack(type, formValues(type, { ...record, ...change })).map(
    field => field.key
  );

describe('docFields', () => {
  it('lets a complete record go on for the three documents', () => {
    ['contract', 'inventory', 'service_order'].forEach(type =>
      expect(held(type)).toEqual([])
    );
  });

  it('holds the PDF back only for what the hub refuses too', () => {
    expect(
      held('contract', {
        originAddress: '',
        freightValue: 'R$ 0,00',
        inventoryRaw: '10',
      })
    ).toEqual(['originAddress', 'freightValue', 'inventoryRaw']);
    expect(held('inventory', { originAddress: '', driverRNTRC: '' })).toEqual(
      []
    );
    // Asked before the inventory goes out, though not printed on it.
    expect(held('inventory', { driverCost: '' })).toEqual(['driverCost']);
    expect(held('service_order', { driverCost: '' })).toEqual([]);
    expect(held('service_order', { driverName: '' })).toEqual(['driverName']);
    expect(held('contract', { name: 'Marina', document: '123' })).toEqual([
      'name',
      'document',
    ]);
  });

  it('asks for the declared value only with insurance', () => {
    expect(held('contract', { insuranceContracted: true })).toEqual([
      'insuranceDeclaredValue',
    ]);
  });

  it('shows the driver where he signs and the price where it belongs', () => {
    expect(groupsFor('contract').some(group => group.key === 'driver')).toBe(
      false
    );
    const order = fieldsFor('service_order').map(field => field.key);
    expect(order).toContain('driverCost');
    expect(order).not.toContain('freightValue');
  });

  it('counts as changed only what is really different', () => {
    const stored = formValues('contract', record);
    const form = {
      ...stored,
      inventoryRaw: '• 1  geladeira\n\n',
      freightValue: 'R$ 4.300,00',
    };
    expect(changedKeys('contract', form, stored)).toEqual(['freightValue']);
  });

  it('turns the service on and off with the list of furniture', () => {
    const save = (value, count) =>
      valuesToSave({ disassemblyItems: value }, ['disassemblyItems'], {
        disassemblyOrigin: count,
      });
    expect(save('guarda-roupa', 0).disassemblyOrigin).toBe(1);
    expect(save('guarda-roupa', 2).disassemblyOrigin).toBe(2);
    expect(save('', 2).disassemblyOrigin).toBe(0);
    expect(valuesToSave({ name: 'X' }, ['name'])).toEqual({ name: 'X' });
  });

  it('reads money and dates the way people type them', () => {
    expect(formatMoney('430000').replace(/\s/g, ' ')).toBe('R$ 4.300,00');
    expect(formatMoney('')).toBe('');
    expect(isoDay('01/01/2030')).toBe('2030-01-01');
    expect(isoDay('2030-01-01T00:00:00Z')).toBe('2030-01-01');
  });

  it('follows the steps of ClickSign', () => {
    expect(stepIndex({ job: 'queued', step: 'queued' })).toBe(1);
    expect(stepIndex({ job: 'preparing' })).toBe(0);
    expect(stepIndex({ job: 'processing', step: 'enviando_documento' })).toBe(
      3
    );
    expect(stepIndex({ job: 'completed' })).toBe(7);
  });
});
