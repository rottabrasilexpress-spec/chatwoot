import { formatHubPhone, hubWrongNumber } from '../rottaHubTrail';

const doc = (phone, state = 'sent') => ({
  state,
  signers: [{ role: 'customer', status: 'pending', phone }],
});

describe('hubWrongNumber', () => {
  it('flags the 17/12 case: invitation sent to another number', () => {
    expect(hubWrongNumber(doc('11983892506'), '+5511976090662')).toEqual({
      sent: '(11) 98389-2506',
      contact: '(11) 97609-0662',
    });
  });

  it('accepts the same number with +55 or without the ninth digit', () => {
    expect(hubWrongNumber(doc('11976090662'), '+5511976090662')).toBeNull();
    expect(hubWrongNumber(doc('1176090662'), '+5511976090662')).toBeNull();
  });

  it('ignores canceled documents and missing phones', () => {
    expect(
      hubWrongNumber(doc('11983892506', 'canceled'), '+5511976090662')
    ).toBeNull();
    expect(hubWrongNumber(doc(null), '+5511976090662')).toBeNull();
    expect(hubWrongNumber(doc('11983892506'), '')).toBeNull();
  });

  it('formats phones', () => {
    expect(formatHubPhone('5516996384777')).toBe('(16) 99638-4777');
    expect(formatHubPhone('4891721470')).toBe('(48) 9172-1470');
  });
});
