import { isWhatsappJid, localPhone } from './rottaPhone';

describe('localPhone', () => {
  it('keeps DDD and number of a Brazilian phone, digits only', () => {
    expect(localPhone('+5583999727929')).toBe('83999727929');
    expect(localPhone('+55 (21) 3333-4444')).toBe('2133334444');
    expect(localPhone('5511987654321')).toBe('11987654321');
  });

  it('keeps the digits of a foreign or short number', () => {
    expect(localPhone('+14155552671')).toBe('14155552671');
    expect(localPhone('+5511')).toBe('5511');
    expect(localPhone('')).toBe('');
    expect(localPhone(null)).toBe('');
  });
});

describe('isWhatsappJid', () => {
  it('spots a WhatsApp address', () => {
    expect(isWhatsappJid('558399@s.whatsapp.net')).toBe(true);
    expect(isWhatsappJid('cliente-123')).toBe(false);
  });
});
