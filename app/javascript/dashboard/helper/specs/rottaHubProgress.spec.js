import { writeHubProgress } from '../rottaHubTrail';

const content = {
  title: 'Preparando o contrato',
  message: 'Lendo a conversa.',
  steps: ['Um', 'Dois', 'Três'],
  step: 0,
};

const fakeWindow = href => {
  const doc = document.implementation.createHTMLDocument('');
  return { closed: false, location: { href }, document: doc };
};

describe('writeHubProgress', () => {
  it('desenha o cartão de progresso numa aba vazia', () => {
    const win = fakeWindow('about:blank');
    expect(writeHubProgress(win, content)).toBe(true);
    expect(win.document.title).toBe('Preparando o contrato');
    const items = win.document.querySelectorAll('li');
    expect(items).toHaveLength(3);
    expect(items[0].className).toBe('active');
    expect(win.document.querySelector('[role="status"]')).not.toBeNull();
  });

  it('não mexe numa aba que já mostra o hub', () => {
    const win = fakeWindow('https://hub.example/');
    expect(writeHubProgress(win, content)).toBe(false);
    expect(win.document.querySelector('main')).toBeNull();
  });

  it('ignora aba fechada ou inexistente', () => {
    expect(writeHubProgress(null, content)).toBe(false);
    expect(writeHubProgress({ closed: true }, content)).toBe(false);
  });
});
