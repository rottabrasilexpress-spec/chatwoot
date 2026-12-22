import {
  closeRottaAi,
  dockRottaAi,
  formatSeconds,
  openRottaAi,
  rottaAiWindow,
  toggleRottaAi,
  whatsappPieces,
} from '../rottaAi';

describe('rottaAi', () => {
  it('shows a WhatsApp text as it will look, without ever making HTML', () => {
    expect(whatsappPieces('*Total:* R$ 10 <b>x</b> _ok_')).toEqual([
      { bold: true, text: 'Total:' },
      { text: ' R$ 10 <b>x</b> ' },
      { italic: true, text: 'ok' },
    ]);
  });

  it('formats the length of a voice question', () => {
    expect(formatSeconds(7)).toBe('0:07');
    expect(formatSeconds(83.4)).toBe('1:23');
  });

  it('opens, restores from the pill and closes with the same button', () => {
    closeRottaAi();
    toggleRottaAi();
    expect(rottaAiWindow.open).toBe(true);

    rottaAiWindow.minimized = true;
    toggleRottaAi();
    expect(rottaAiWindow).toMatchObject({ open: true, minimized: false });

    toggleRottaAi();
    expect(rottaAiWindow.open).toBe(false);
  });

  it('remembers where the person prefers it', () => {
    openRottaAi();
    dockRottaAi(true);
    expect(window.localStorage.getItem('rotta-ai-docked')).toBe('1');
    dockRottaAi(false);
    expect(window.localStorage.getItem('rotta-ai-docked')).toBe('0');
  });
});
