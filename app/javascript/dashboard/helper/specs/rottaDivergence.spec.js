import { shouldCheckDraft, withTimeout } from '../rottaDivergence';

describe('shouldCheckDraft', () => {
  it('checks drafts with facts that can contradict the chat', () => {
    [
      'Sua coleta fica para o dia 20',
      'Combinado, coletamos em 20/12 pela manhã',
      'O valor fica R$ 3.500,00',
      'Vamos levar 2 ajudantes na origem',
      'Na sexta passamos aí',
      'Confirma o endereço: Rua das Flores, 10?',
    ].forEach(text => expect(shouldCheckDraft(text)).toBe(true));
  });

  it('lets greetings and short replies go at once', () => {
    [
      'Bom dia!',
      'ok',
      'Obrigado, Nayane 😊',
      'Perfeito, já te retorno',
    ].forEach(text => expect(shouldCheckDraft(text)).toBe(false));
  });
});

describe('withTimeout', () => {
  it('gives up when the check takes too long', async () => {
    await expect(withTimeout(new Promise(() => {}), 10)).rejects.toThrow(
      'timeout'
    );
  });
});
