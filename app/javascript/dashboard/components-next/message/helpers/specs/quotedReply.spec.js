import { parseQuotedReply, unfoldQuotedReplies } from '../rottaMessageUi';

const QUOTE =
  '> Rotta Brasil Express\n> Entendi certinho, Maria Eliza! Fechamos no valor de R$ 5.100,00.\n>\n> Pra fechar, me passa:\n> 1. Endereço completo de origem\n\n---\n\n**Reply:**\nVamos fechar nessa cotação';

describe('quoted WhatsApp replies', () => {
  it('splits author, quote and answer', () => {
    const parsed = parseQuotedReply(QUOTE);
    expect(parsed.author).toBe('Rotta Brasil Express');
    expect(parsed.quote).toContain('Fechamos no valor de R$ 5.100,00.');
    expect(parsed.reply).toBe('Vamos fechar nessa cotação');
  });

  it('links the answer to the quoted message and drops the "Reply:" text', () => {
    const messages = [
      { id: 1, messageType: 1, content: 'Oi' },
      {
        id: 2,
        messageType: 1,
        content:
          'Entendi certinho, Maria Eliza! *Fechamos no valor de R$ 5.100,00.*\n\nPra fechar, me passa:\n1. Endereço completo de origem',
      },
      { id: 3, messageType: 0, content: QUOTE, contentAttributes: {} },
    ];
    const [, , reply] = unfoldQuotedReplies(messages);
    expect(reply.content).toBe('Vamos fechar nessa cotação');
    expect(reply.contentAttributes.inReplyTo).toBe(2);
  });

  it('keeps the quote text when the original is not loaded', () => {
    const [reply] = unfoldQuotedReplies([
      { id: 9, messageType: 0, content: QUOTE, contentAttributes: {} },
    ]);
    expect(reply.contentAttributes.inReplyTo).toBeUndefined();
    expect(reply.contentAttributes.rottaQuote.author).toBe(
      'Rotta Brasil Express'
    );
  });

  it('shows a reaction under the quote and leaves plain messages alone', () => {
    const reaction = {
      id: 4,
      content:
        '> Lucas\n> 📷 Foto\n\n---\n\n**Reply:**\n🙏 Reagiu a uma mensagem',
    };
    const plain = { id: 5, content: 'Bom dia' };
    const [shown, same] = unfoldQuotedReplies([reaction, plain]);
    expect(shown.content).toBe('🙏 Reagiu a uma mensagem');
    expect(shown.contentAttributes.rottaQuote.content).toBe('📷 Foto');
    expect(same).toBe(plain);
  });
});
