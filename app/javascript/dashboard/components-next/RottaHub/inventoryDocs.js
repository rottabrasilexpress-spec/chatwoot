// Helpers for the inventory pop-up: the driver's WhatsApp in the format
// ClickSign takes, and the files prepared in the browser before the hub reads
// them (photos shrunk, PDFs rendered to images with their text layer).

export const DOC_SLOTS = ['cnh', 'crlv', 'rntrc'];
export const MAX_FILES = 3;
const MAX_UPLOAD_BYTES = 3 * 1024 * 1024;
const MAX_PDF_BYTES = 2 * 1024 * 1024;
const MAX_IMAGE_SIDE = 2000;
const PDFJS_VERSION = '3.11.174';
const PDFJS_BASE = `https://cdnjs.cloudflare.com/ajax/libs/pdf.js/${PDFJS_VERSION}`;

export const SLOT_FIELDS = {
  cnh: [
    'driverName',
    'driverDocument',
    'driverCNH',
    'driverCategory',
    'driverValidity',
  ],
  crlv: ['vehiclePlate', 'vehicleModel'],
  rntrc: ['driverRNTRC'],
};

const digitsOf = value => String(value || '').replace(/\D/g, '');

// Area code + mobile, no +55: "11965927865". Anything else is ''.
// DDD + 8 or 9 digits: many WhatsApp accounts are still registered without
// the extra 9, so the length alone says nothing. WhatsApp itself is asked
// whether the number exists (checkDriverWhatsapp).
export const whatsappDigits = value => {
  let digits = digitsOf(value);
  if (digits.length >= 12 && digits.startsWith('55')) digits = digits.slice(2);
  return /^[1-9][1-9](?:9\d{8}|\d{8})$/.test(digits) ? digits : '';
};

export const formatWhatsapp = value => {
  let digits = digitsOf(value);
  if (digits.length >= 12 && digits.startsWith('55')) digits = digits.slice(2);
  digits = digits.slice(0, 11);
  if (digits.length <= 2) return digits ? `(${digits}` : '';
  if (digits.length <= 6) return `(${digits.slice(0, 2)}) ${digits.slice(2)}`;
  // (48) 9172-1470 without the 9, (48) 99172-1470 with it.
  const split = digits.length === 11 ? 7 : 6;
  return `(${digits.slice(0, 2)}) ${digits.slice(2, split)}-${digits.slice(split)}`;
};

// What is wrong with the number, so the pop-up can say it in plain words.
export const whatsappIssue = (value, clientPhone) => {
  let digits = digitsOf(value);
  if (!digits) return 'EMPTY';
  if (digits.length >= 12 && digits.startsWith('55')) digits = digits.slice(2);
  if (digits.length < 10) return 'INCOMPLETE';
  if (!whatsappDigits(digits)) return 'INVALID';
  let client = digitsOf(clientPhone);
  if (client.length >= 12 && client.startsWith('55')) client = client.slice(2);
  // Area code + last 8 digits: an old number saved without the 9 still counts.
  const key = number => number.slice(0, 2) + number.slice(-8);
  if (client.length >= 10 && key(client) === key(digits))
    return 'SAME_AS_CLIENT';
  return '';
};

export const formatDate = value => {
  const match = String(value || '').match(/^(\d{4})-(\d{2})-(\d{2})$/);
  return match ? `${match[3]}/${match[2]}/${match[1]}` : String(value || '');
};

export const formatCpf = value => {
  const digits = digitsOf(value);
  return digits.length === 11
    ? digits.replace(/(\d{3})(\d{3})(\d{3})(\d{2})/, '$1.$2.$3-$4')
    : String(value || '');
};

export const fileSize = bytes => {
  const size = Number(bytes) || 0;
  if (size >= 1024 * 1024)
    return `${(size / 1024 / 1024).toFixed(1).replace('.', ',')} MB`;
  return `${Math.max(1, Math.round(size / 1024))} KB`;
};

const blobToBase64 = blob =>
  new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result).split(',')[1] || '');
    reader.onerror = () => reject(reader.error);
    reader.readAsDataURL(blob);
  });

const canvasToBlob = (canvas, quality) =>
  new Promise(resolve => {
    canvas.toBlob(resolve, 'image/jpeg', quality);
  });

const loadImage = file =>
  new Promise((resolve, reject) => {
    const url = URL.createObjectURL(file);
    const image = new Image();
    image.onload = () => {
      URL.revokeObjectURL(url);
      resolve(image);
    };
    image.onerror = () => {
      URL.revokeObjectURL(url);
      reject(new Error('IMAGE_UNREADABLE'));
    };
    image.src = url;
  });

// Photos from a phone are 3–8 MB: shrink them to a sharp JPEG the reader
// handles well. A small image goes as it is.
const prepareImage = async file => {
  const image = await loadImage(file);
  const longest = Math.max(image.naturalWidth, image.naturalHeight);
  if (file.size <= 900 * 1024 && longest <= MAX_IMAGE_SIDE) {
    return {
      content_type: file.type,
      data: await blobToBase64(file),
      size: file.size,
    };
  }
  const scale = Math.min(1, MAX_IMAGE_SIDE / longest);
  const canvas = document.createElement('canvas');
  canvas.width = Math.round(image.naturalWidth * scale);
  canvas.height = Math.round(image.naturalHeight * scale);
  canvas.getContext('2d').drawImage(image, 0, 0, canvas.width, canvas.height);
  let blob = await canvasToBlob(canvas, 0.85);
  if (blob && blob.size > MAX_UPLOAD_BYTES)
    blob = await canvasToBlob(canvas, 0.7);
  if (!blob) throw new Error('IMAGE_UNREADABLE');
  return {
    content_type: 'image/jpeg',
    data: await blobToBase64(blob),
    size: blob.size,
  };
};

let pdfjsPromise = null;
const loadPdfjs = () => {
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

// The same as the hub's own inventory tab: up to two pages rendered to JPEG
// plus the PDF's text layer (a CNH-e or CRLV-e carries its fields as text).
const preparePdfPages = async file => {
  try {
    const pdfjs = await loadPdfjs();
    const pdf = await pdfjs.getDocument({ data: await file.arrayBuffer() })
      .promise;
    const pages = [];
    const texts = [];
    for (let index = 1; index <= Math.min(pdf.numPages, 2); index += 1) {
      // eslint-disable-next-line no-await-in-loop
      const page = await pdf.getPage(index);
      const base = page.getViewport({ scale: 1 });
      const viewport = page.getViewport({
        scale: Math.min(2.5, 1600 / Math.max(base.width, base.height)),
      });
      const canvas = document.createElement('canvas');
      canvas.width = Math.round(viewport.width);
      canvas.height = Math.round(viewport.height);
      // eslint-disable-next-line no-await-in-loop
      await page.render({ canvasContext: canvas.getContext('2d'), viewport })
        .promise;
      // eslint-disable-next-line no-await-in-loop
      const blob = await canvasToBlob(canvas, 0.85);
      // eslint-disable-next-line no-await-in-loop
      const data = blob ? await blobToBase64(blob) : '';
      if (data) pages.push({ mimeType: 'image/jpeg', data });
      // eslint-disable-next-line no-await-in-loop
      const content = await page.getTextContent();
      // One line per text line, as the hub's own tab sends it: the hub reads
      // the CRLV model and the RNTRC from the line after their labels.
      texts.push(
        content.items
          .map(item => `${item.str}${item.hasEOL ? '\n' : ' '}`)
          .join('')
          .replace(/[ \t]+\n/g, '\n')
          .trim()
      );
    }
    return { pages, text: texts.join('\n').trim() };
  } catch (error) {
    // Without pdf.js the hub still reads the PDF file itself.
    return { pages: [], text: '' };
  }
};

export const ACCEPTED_TYPES = [
  'application/pdf',
  'image/jpeg',
  'image/png',
  'image/webp',
];

// { file: {name, content_type, data, size}, pages, text } or an error code.
export const prepareDocument = async file => {
  if (/heic|heif/i.test(file.type) || /\.(heic|heif)$/i.test(file.name)) {
    throw new Error('HEIC');
  }
  if (!ACCEPTED_TYPES.includes(file.type)) throw new Error('TYPE');
  if (file.type === 'application/pdf') {
    // The PDF travels with its rendered pages: 2 MB keeps the request under
    // the hub's 4.5 MB limit.
    if (file.size > MAX_PDF_BYTES) throw new Error('PDF_TOO_BIG');
    const [data, rendered] = await Promise.all([
      blobToBase64(file),
      preparePdfPages(file),
    ]);
    return {
      file: {
        name: file.name,
        content_type: file.type,
        data,
        size: file.size,
      },
      ...rendered,
    };
  }
  const image = await prepareImage(file);
  if (image.size > MAX_UPLOAD_BYTES) throw new Error('IMAGE_TOO_BIG');
  return {
    file: { name: file.name, ...image },
    pages: [],
    text: '',
  };
};

export const newSessionId = () =>
  window.crypto?.randomUUID
    ? window.crypto.randomUUID()
    : 'xxxxxxxx-xxxx-4xxx-8xxx-xxxxxxxxxxxx'.replace(/x/g, () =>
        Math.floor(Math.random() * 16).toString(16)
      );
