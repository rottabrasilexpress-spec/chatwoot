import { reactive } from 'vue';
import { countPdfPages } from '../helpers/rottaMessageUi';

// Page counts of PDFs seen this session, by URL, so the card's "3 páginas"
// survives scrolling a message out of the list and back.
const pages = reactive(new Map());
const pending = new Set();

// Small files are read in full to count pages; big ones only when the
// viewer has already downloaded them.
const MAX_AUTO_BYTES = 3 * 1024 * 1024;

export const rememberPdfPages = (url, count) => {
  if (url && count > 0) pages.set(url, count);
};

export const pdfPagesFor = url => pages.get(url) || 0;

export const loadPdfPages = async (url, size) => {
  if (!url || pages.has(url) || pending.has(url)) return;
  if (!size || size > MAX_AUTO_BYTES) return;
  pending.add(url);
  try {
    const response = await fetch(url, { credentials: 'same-origin' });
    if (!response.ok) return;
    const buffer = await response.arrayBuffer();
    rememberPdfPages(
      url,
      countPdfPages(new TextDecoder('latin1').decode(buffer))
    );
  } catch {
    // The card simply shows no page count.
  } finally {
    pending.delete(url);
  }
};
