import {
  freightProfile,
  isPreviousMove,
  moveNumber,
  newMoveOf,
  profileFreights,
  wasUsed,
} from '../rottaHubTrail';

const freight = (id, state, extra = {}) => ({
  id,
  status: 'active',
  docs: { contract: { state } },
  ...extra,
});
const client = (freights, current) => ({
  custom_attributes: {
    rotta_hub: { linked: true, freights },
    ...(current ? { rotta_moves: { current: { freight_id: current } } } : {}),
  },
});

describe('a client moving again', () => {
  const old = freight('a', 'signed');
  const fresh = freight('b', 'missing', { number: 2 });

  it('leaves a client of a single move as before', () => {
    const contact = client([old]);
    expect(newMoveOf(contact)).toBeNull();
    expect(profileFreights(contact)).toEqual([old]);
    expect(profileFreights({})).toEqual([]);
    expect(moveNumber(old)).toBe(1);
  });

  it('only offers another move after something was made', () => {
    expect(wasUsed(old)).toBe(true);
    expect(wasUsed(fresh)).toBe(false);
    expect(wasUsed(freight('c', 'archived'))).toBe(false);
  });

  it('puts the new move in the profile and waits for its contract', () => {
    const contact = client([fresh, old], 'b');
    expect(newMoveOf(contact)).toMatchObject({
      waiting: true,
      freight: { id: 'b' },
    });
    expect(profileFreights(contact).map(item => item.id)).toEqual(['b']);
    expect(moveNumber(fresh)).toBe(2);
  });

  it('stops waiting when the contract is sent', () => {
    const contact = client([freight('b', 'sent'), old], 'b');
    expect(newMoveOf(contact).waiting).toBe(false);
  });

  it('keeps the route of each move apart', () => {
    const contact = client([fresh, old], 'b');
    contact.custom_attributes.rotta_move_profile = { origin: 'Nova' };
    contact.custom_attributes.rotta_moves.past = [
      { freight_id: 'a', profile: { origin: 'Antiga' } },
    ];
    expect(freightProfile(contact, 'a').origin).toBe('Antiga');
    expect(freightProfile(contact, 'b').origin).toBe('Nova');
    expect(isPreviousMove(contact, 'a')).toBe(true);
    expect(isPreviousMove(client([old]), 'a')).toBe(false);
    expect(freightProfile(client([old]), 'a')).toEqual({});
  });

  it('cannot be undone after the contract was filled in', () => {
    const contact = client([fresh, old], 'b');
    expect(newMoveOf(contact).canUndo).toBe(true);
    contact.custom_attributes.rotta_moves.current.calendar = '2026-12-27';
    expect(newMoveOf(contact)).toMatchObject({ waiting: true, canUndo: false });
  });

  it('ignores a move the hub no longer shows', () => {
    expect(newMoveOf(client([old], 'gone'))).toBeNull();
  });
});
