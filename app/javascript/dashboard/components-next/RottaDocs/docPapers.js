import { isoDay } from './docFields';

// What was read on each paper of the client and of the driver, next to what is
// registered. Only the chat's own copy: nothing here decides the document.
export const PAPER = {
  cnh: { name: 'CNH', icon: 'i-lucide-id-card' },
  rg: { name: 'RG', icon: 'i-lucide-id-card' },
  cpf: { name: 'CPF', icon: 'i-lucide-id-card' },
  cnpj: { name: 'Cartão CNPJ', icon: 'i-lucide-building-2' },
  crlv: { name: 'Documento do veículo', icon: 'i-lucide-truck' },
  rntrc: { name: 'ANTT', icon: 'i-lucide-badge-check' },
};
const WHO = { customer: 'do cliente', driver: 'do motorista' };
const OF_VEHICLE = ['crlv', 'rntrc'];

export const paperTitle = paper => {
  const kind = PAPER[paper.reading?.kind];
  if (!kind) return `Documento ${WHO[paper.who]}`;
  return OF_VEHICLE.includes(paper.reading.kind)
    ? kind.name
    : `${kind.name} ${WHO[paper.who]}`;
};
export const paperIcon = paper =>
  PAPER[paper.reading?.kind]?.icon || 'i-lucide-file-text';

const numbers = value =>
  String(value ?? '')
    .replace(/\D/g, '')
    .replace(/^0+/, '');
const words = value =>
  String(value ?? '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^a-z0-9]+/gi, ' ')
    .trim()
    .toUpperCase();
const SAME = {
  document: numbers,
  driverDocument: numbers,
  driverCNH: numbers,
  driverRNTRC: numbers,
  birthDate: isoDay,
  driverValidity: isoDay,
  vehiclePlate: value => words(value).replace(/ /g, ''),
  driverCategory: words,
  name: words,
  driverName: words,
};

// same | differs | empty (nothing registered) | info (only shown)
export const compareField = (key, read, form) => {
  if (!SAME[key] || !(key in form)) return 'info';
  if (!String(form[key] ?? '').trim()) return 'empty';
  return SAME[key](read) === SAME[key](form[key]) ? 'same' : 'differs';
};

// waiting | reading | failed | same | differs | read
export const paperState = (paper, form) => {
  const { status, fields = [] } = paper.reading || {};
  if (status === 'reading') return 'reading';
  if (status === 'failed') return 'failed';
  if (status !== 'read') return 'waiting';
  const compared = fields.map(field =>
    compareField(field.key, field.value, form)
  );
  if (compared.includes('differs')) return 'differs';
  if (compared.includes('empty')) return 'empty';
  return compared.includes('same') ? 'same' : 'read';
};

export const isPicture = paper =>
  /^image\//.test(paper.content_type || '') ||
  /\.(jpe?g|png|webp)$/i.test(paper.name || '');

// The client's draft, before being saved, shown like any other paper.
export const draftPapers = (files, reading, notes, read) =>
  files.map((file, index) => ({
    ...file,
    id: `draft-${index}`,
    who: 'customer',
    draft: true,
    reading: {
      status: { reading: 'reading', failed: 'failed', done: 'read' }[reading],
      kind: read?.kind || '',
      notes: index ? [] : notes,
      fields: [
        ['name', 'Nome'],
        ['document', 'CPF ou CNPJ'],
        ['birthDate', 'Nascimento'],
      ]
        .filter(([key]) => !index && read?.[key])
        .map(([key, label]) => ({ key, label, value: read[key] })),
    },
  }));
