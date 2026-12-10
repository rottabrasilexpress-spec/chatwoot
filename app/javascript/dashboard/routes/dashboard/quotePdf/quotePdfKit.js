// Carrega o jsPDF e as imagens do talão só quando a aba PDF é aberta, e
// entrega o arquivo pronto (Blob) para a prévia e o download.
import logoUrl from './assets/quote-logo.png';
import markUrl from './assets/quote-mark.png';
import whatsappUrl from './assets/quote-icon-whatsapp.png';
import mailUrl from './assets/quote-icon-mail.png';
import webUrl from './assets/quote-icon-web.png';
import instagramUrl from './assets/quote-icon-instagram.png';
import { buildQuotePdf } from './quotePdfDocument.js';

const bytes = async url => {
  const response = await fetch(url);
  if (!response.ok) throw new Error(`Imagem do PDF indisponível: ${url}`);
  return new Uint8Array(await response.arrayBuffer());
};

let kitPromise = null;

const loadKit = () => {
  if (!kitPromise) {
    kitPromise = Promise.all([
      import('jspdf'),
      bytes(logoUrl),
      bytes(markUrl),
      bytes(whatsappUrl),
      bytes(mailUrl),
      bytes(webUrl),
      bytes(instagramUrl),
    ])
      .then(([module, logo, mark, whatsapp, mail, web, instagram]) => ({
        JsPdf: module.jsPDF,
        assets: { logo, mark, icons: { whatsapp, mail, web, instagram } },
      }))
      .catch(error => {
        kitPromise = null;
        throw error;
      });
  }
  return kitPromise;
};

export const renderQuotePdf = async (data, options = {}) => {
  const { JsPdf, assets } = await loadKit();
  const result = buildQuotePdf(JsPdf, data, assets, options);
  return {
    blob: result.doc.output('blob'),
    fileName: result.fileName,
    number: result.number,
    pages: result.pages,
  };
};

// Salva o arquivo pelo navegador (também funciona no celular).
export const downloadBlob = (blob, fileName) => {
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = fileName;
  link.rel = 'noopener';
  link.style.display = 'none';
  document.body.appendChild(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(url), 60000);
};
