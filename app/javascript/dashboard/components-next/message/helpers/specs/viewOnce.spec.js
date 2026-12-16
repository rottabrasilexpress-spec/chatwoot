import { getPreviewContent, isViewOnceNotice } from '../messageContent';

const NOTICE =
  '[Undecryptable] [media] [view_once] Não foi possível descriptografar a mensagem. Abra o WhatsApp no seu celular para visualizá-la.';

describe('view once notice', () => {
  it('recognises the Uazapi notice', () => {
    expect(isViewOnceNotice(NOTICE)).toBe(true);
  });

  it('leaves normal text alone', () => {
    expect(isViewOnceNotice('Olá, tudo bem?')).toBe(false);
    expect(isViewOnceNotice('[view_once] citado no meio')).toBe(false);
    expect(isViewOnceNotice(null)).toBe(false);
  });

  it('shows a clean line in the conversation list', () => {
    expect(getPreviewContent(NOTICE)).toBe('⓵ Mídia de visualização única');
    expect(getPreviewContent('oi')).toBe('oi');
  });
});
