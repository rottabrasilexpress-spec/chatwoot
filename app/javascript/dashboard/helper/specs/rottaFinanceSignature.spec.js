import {
  inlineFinanceSignature,
  splitFinanceSignature,
} from '../rottaFinanceSignature';
import { getPreviewContent } from 'dashboard/components-next/message/helpers/messageContent';
import { parseQuoteText } from 'dashboard/routes/dashboard/quotePdf/quoteParser';

const SIGN = '> 💼 *Setor Financeiro*\n> Rotta Brasil Express\n\n';

describe('assinatura do Setor Financeiro', () => {
  it('separa a assinatura do texto da calculadora', () => {
    expect(splitFinanceSignature(`${SIGN}Maria, segue o valor.`)).toEqual({
      signed: true,
      body: 'Maria, segue o valor.',
    });
  });

  it('não mexe em mensagem comum nem em citação do WhatsApp', () => {
    const quoted = '> Maria\n> bom dia\n\n---\n\n**Reply:**\nOlá!';
    [
      quoted,
      'O Setor Financeiro vai revisar.',
      'Falei com o\n> Setor Financeiro',
      '',
    ].forEach(text =>
      expect(splitFinanceSignature(text)).toEqual({ signed: false, body: text })
    );
    expect(splitFinanceSignature(undefined).signed).toBe(false);
  });

  it('mostra quem enviou na lista de conversas', () => {
    expect(inlineFinanceSignature(`${SIGN}Maria, segue.`)).toBe(
      'Setor Financeiro: Maria, segue.'
    );
    expect(getPreviewContent(`${SIGN}Maria, segue.`)).toBe(
      'Setor Financeiro: Maria, segue.'
    );
    expect(getPreviewContent('Oi!')).toBe('Oi!');
  });

  it('não entra no PDF do orçamento', () => {
    const quote =
      '*ORÇAMENTO FINAL - ROTTA BRASIL EXPRESS*\n👤 *CLIENTE:* Maria\n📍 *ORIGEM: Campinas (SP)*\n📍 *DESTINO: Curitiba (PR)*\n*Valor:* ✅ *R$ 3.890,00*';
    expect(parseQuoteText(SIGN + quote)).toEqual(parseQuoteText(quote));
  });
});
