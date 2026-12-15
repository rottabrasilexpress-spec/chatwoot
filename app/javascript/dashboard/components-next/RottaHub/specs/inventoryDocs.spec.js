import {
  fileSize,
  formatCpf,
  formatDate,
  formatWhatsapp,
  whatsappDigits,
  whatsappIssue,
} from '../inventoryDocs';

describe('inventoryDocs', () => {
  describe('whatsappDigits', () => {
    it('keeps area code + mobile and drops the country code', () => {
      expect(whatsappDigits('+55 (11) 96592-7865')).toBe('11965927865');
      expect(whatsappDigits('5511965927865')).toBe('11965927865');
      expect(whatsappDigits('(11) 96592-7865')).toBe('11965927865');
    });

    it('keeps the 55 area code of Rio Grande do Sul', () => {
      expect(whatsappDigits('(55) 99123-4567')).toBe('55991234567');
      expect(whatsappDigits('+55 55 99123-4567')).toBe('55991234567');
    });

    it('rejects landlines, short numbers and bad area codes', () => {
      expect(whatsappDigits('(48) 9172-1470')).toBe('4891721470');
      expect(whatsappDigits('+55 48 9172-1470')).toBe('4891721470');
      expect(whatsappDigits('11 9659')).toBe('');
      expect(whatsappDigits('(01) 96592-7865')).toBe('');
      expect(whatsappDigits('(11) 86592-7865')).toBe('');
    });
  });

  describe('whatsappIssue', () => {
    it('explains what is wrong', () => {
      expect(whatsappIssue('', '')).toBe('EMPTY');
      expect(whatsappIssue('(11) 9659', '')).toBe('INCOMPLETE');
      expect(whatsappIssue('(48) 9172-1470', '')).toBe('');
      expect(whatsappIssue('(48) 9172-147', '')).toBe('INCOMPLETE');
      expect(whatsappIssue('(11) 86592-7865', '')).toBe('INVALID');
      expect(whatsappIssue('(11) 96592-7865', '')).toBe('');
    });

    it("refuses the client's own number", () => {
      expect(whatsappIssue('(11) 96592-7865', '+5511965927865')).toBe(
        'SAME_AS_CLIENT'
      );
      expect(whatsappIssue('(11) 96592-7865', '+5511999990000')).toBe('');
      // Old client number saved without the 9.
      expect(whatsappIssue('(11) 96592-7865', '+551165927865')).toBe(
        'SAME_AS_CLIENT'
      );
    });
  });

  it('masks the number while typing', () => {
    expect(formatWhatsapp('1')).toBe('(1');
    expect(formatWhatsapp('11965')).toBe('(11) 965');
    expect(formatWhatsapp('11965927865')).toBe('(11) 96592-7865');
    expect(formatWhatsapp('5511965927865')).toBe('(11) 96592-7865');
    expect(formatWhatsapp('4891721470')).toBe('(48) 9172-1470');
    expect(formatWhatsapp('119659278651234')).toBe('(11) 96592-7865');
  });

  it('formats dates, CPF and sizes for reading', () => {
    expect(formatDate('2030-02-06')).toBe('06/02/2030');
    expect(formatDate('06/02/2030')).toBe('06/02/2030');
    expect(formatCpf('23041234491')).toBe('230.412.344-91');
    expect(formatCpf('230.412.344-91')).toBe('230.412.344-91');
    expect(fileSize(265 * 1024)).toBe('265 KB');
    expect(fileSize(2.5 * 1024 * 1024)).toBe('2,5 MB');
  });
});
