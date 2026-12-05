import {
  formatContactCard,
  formatEventCard,
  formatPixCard,
} from './rottaAttachFormatters';

describe('rottaAttachFormatters', () => {
  it('formats the company Pix with the receiver when present', () => {
    expect(
      formatPixCard({ key: ' 12.345.678/0001-90 ', holder: 'Rotta' })
    ).toBe('*Pagamento via Pix*\nChave: 12.345.678/0001-90\nFavorecido: Rotta');
    expect(formatPixCard({ key: 'pix@rotta.com' })).toBe(
      '*Pagamento via Pix*\nChave: pix@rotta.com'
    );
    expect(formatPixCard({ key: '  ' })).toBe('');
  });

  it('formats a contact only when name and phone are filled', () => {
    expect(formatContactCard({ name: 'Caio', phone: '11 99999-0000' })).toBe(
      '*Contato: Caio*\nTelefone: 11 99999-0000'
    );
    expect(formatContactCard({ name: 'Caio', phone: '' })).toBe('');
  });

  it('formats an event with a Brazilian date, optional time and place', () => {
    expect(
      formatEventCard({
        name: 'Coleta',
        date: '2026-12-10',
        time: '08:30',
        place: 'Rua A, 10',
      })
    ).toBe('*Coleta*\nData: 10/12/2026 às 08:30\nLocal: Rua A, 10');
    expect(formatEventCard({ name: 'Coleta', date: '2026-12-10' })).toBe(
      '*Coleta*\nData: 10/12/2026'
    );
    expect(formatEventCard({ name: '', date: '2026-12-10' })).toBe('');
  });
});
