import {
  barText,
  factsOf,
  linkMarks,
  linkSignature,
  roadOf,
  noteOf,
  quoteText,
  roleText,
} from '../rottaLinkedMoves';

const mark = { contact_id: 7, role: 'quoted', state: 'confirmed', at: 'x' };
const contact = links => ({
  id: 1,
  custom_attributes: { rotta_linked_quotes: { links } },
});
const ana = {
  contact_id: 7,
  name: 'Ana Teste',
  role: 'quoted',
  state: 'confirmed',
  relation: 'esposa',
  stage: 'Orçamento feito',
  move: {
    price: 4850,
    sent_on: '2026-12-26',
    expired: false,
    route: 'Santo André/SP para Curitiba/PR',
    date: '18/01/2027',
    lacking: ['contrato'],
  },
};

describe('rottaLinkedMoves', () => {
  it('reads only well formed links', () => {
    expect(linkMarks(undefined)).toEqual([]);
    expect(linkMarks(contact('x'))).toEqual([]);
    expect(linkMarks(contact([null, {}, mark]))).toEqual([mark]);
  });

  it('changes the signature when a link is confirmed, not when a limit is counted', () => {
    const before = contact([mark]);
    const counted = contact([mark]);
    counted.custom_attributes.rotta_linked_quotes.tries = [{ key: 'a' }];
    expect(linkSignature(counted)).toBe(linkSignature(before));
    expect(linkSignature(contact([{ ...mark, state: 'doubt' }]))).not.toBe(
      linkSignature(before)
    );
    expect(linkSignature(contact([]))).toBe('');
  });

  it('says what each person did', () => {
    expect(roleText(ana)).toBe('Fez o orçamento (esposa)');
    expect(roleText({ role: 'quoted' })).toBe('Fez o orçamento');
    expect(roleText({ role: 'came', relation: 'esposa' })).toBe(
      'Veio falar desta mudança'
    );
  });

  it('shows the last quote, its day and whether it expired', () => {
    expect(quoteText(ana.move)).toBe('R$ 4.850,00, em 26/12');
    expect(quoteText({ price: 4850, expired: true })).toBe(
      'R$ 4.850,00, vencido'
    );
    expect(quoteText({ price: null })).toBe('');
  });

  it('lists only the facts that exist', () => {
    expect(factsOf(ana).map(fact => fact.label)).toEqual([
      'Etapa',
      'Orçamento',
      'Rota',
      'Coleta',
      'Falta',
    ]);
    expect(factsOf({ move: null })).toEqual([
      { label: 'Orçamento', value: 'Ainda sem valor' },
    ]);
  });

  it('tells where the contract stays, or why a link is in doubt', () => {
    expect(noteOf(ana, 'Ana')).toContain('no atendimento de Ana');
    expect(noteOf({ ...ana, role: 'came' }, 'Zé')).toContain(
      'neste atendimento'
    );
    expect(noteOf({ ...ana, state: 'doubt', why: 'negou' }, 'Ana')).toContain(
      'não autorizou'
    );
    expect(noteOf({ ...ana, state: 'doubt', why: 'outra' }, 'Ana')).toContain(
      'Confira'
    );
  });

  it('writes one line for the conversation, never sure about a doubt', () => {
    expect(barText(ana)).toBe('Mesma mudança que Ana cotou (esposa)');
    expect(barText({ ...ana, role: 'came', name: 'Zé Teste' })).toBe(
      'Zé também fala desta mudança'
    );
    expect(barText({ ...ana, state: 'doubt' })).toBe(
      'Pode ser a mesma mudança de Ana'
    );
  });
});

describe('roadOf', () => {
  const step = (key, state) => ({ key, state });

  it('runs, asks to try again and folds when all is well', () => {
    expect(
      roadOf([step('ligar', 'done'), step('perfil', 'doing')])
    ).toMatchObject({
      title: 'Vinculando as conversas',
      isRunning: true,
      ended: 1,
    });
    expect(
      roadOf([step('ligar', 'done'), step('perfil', 'failed')])
    ).toMatchObject({
      hasFailed: true,
      isSettled: false,
    });
    expect(
      roadOf([step('ligar', 'done'), step('perfil', 'skipped')])
    ).toMatchObject({
      title: 'Tudo vinculado',
      isSettled: true,
    });
  });

  it('does not wait for the call to say the rest is done', () => {
    const road = roadOf([step('ligar', 'done'), step('chamada', 'waiting')]);
    expect(road).toMatchObject({ title: 'Tudo vinculado', isSettled: false });
  });
});
