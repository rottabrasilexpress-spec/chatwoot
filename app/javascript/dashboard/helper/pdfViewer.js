const PDFJS_BASE = 'https://cdnjs.cloudflare.com/ajax/libs/pdf.js/3.11.174';

// Android browsers do not draw a PDF inside a page, and iPhone and iPad draw
// only its first page. There the pages are drawn by pdf.js instead.
export const drawsPdfInPage = () => {
  const { pdfViewerEnabled, userAgent = '', maxTouchPoints = 0 } = navigator;
  const isAppleTouch =
    /iPad|iPhone|iPod/.test(userAgent) ||
    (/Macintosh/.test(userAgent) && maxTouchPoints > 1);
  return pdfViewerEnabled !== false && !isAppleTouch;
};

let pdfjsPromise = null;
export const loadPdfjs = () => {
  if (window.pdfjsLib) return Promise.resolve(window.pdfjsLib);
  pdfjsPromise ||= new Promise((resolve, reject) => {
    const script = document.createElement('script');
    script.src = `${PDFJS_BASE}/pdf.min.js`;
    script.onload = () => {
      window.pdfjsLib.GlobalWorkerOptions.workerSrc = `${PDFJS_BASE}/pdf.worker.min.js`;
      resolve(window.pdfjsLib);
    };
    script.onerror = () => {
      pdfjsPromise = null;
      reject(new Error('PDF_READER_UNAVAILABLE'));
    };
    document.head.append(script);
  });
  return pdfjsPromise;
};
