// Helpers, disassembly and assembly of a move: what the client takes, in the
// move profile and in the contract. Every change is asked first
// (ServiceConfirm.vue) and both places keep the same answer.
import { assemblyPieces, assemblyVerdict } from './rottaAssembly';

export const NOT_NEEDED = 'Não precisa';
export const MAX_HELPERS = 20;

// key: in the move profile; form: in the contract.
export const SERVICES = [
  {
    key: 'helpers_origin',
    form: 'helpersOrigin',
    kind: 'count',
    label: 'Ajudantes na coleta',
  },
  {
    key: 'helpers_destination',
    form: 'helpersDestination',
    kind: 'count',
    label: 'Ajudantes na entrega',
  },
  {
    key: 'disassembly_items',
    form: 'disassemblyItems',
    kind: 'list',
    label: 'Desmontar na coleta',
    noun: 'desmontagem',
  },
  {
    key: 'assembly_items',
    form: 'assemblyItems',
    kind: 'list',
    label: 'Montar na entrega',
    noun: 'montagem',
  },
];
export const serviceOf = key => SERVICES.find(item => item.key === key);

// "[2] Guarda-roupa (casal)" → 2 × "Guarda-roupa (casal)"
export const servicePieces = value =>
  assemblyPieces(value).map(({ line }) => {
    const [mark, quantity] = line.match(/^\[(\d+)\]\s*/) || ['', '1'];
    return {
      line,
      name: line.slice(mark.length).trim(),
      quantity: Number(quantity) || 1,
    };
  });

const lineOf = ({ name, quantity }) =>
  Number(quantity) > 1 ? `[${quantity}] ${name}` : name;
export const pieceText = ({ name, quantity }) =>
  quantity > 1 ? `${quantity}× ${name}` : name;

const cleanName = name =>
  String(name || '')
    .replace(/^[\s•*\-[\]]+/, '')
    .replace(/\s+/g, ' ')
    .trim();
const writeList = pieces =>
  pieces.map(piece => `• ${piece.line || lineOf(piece)}`).join('\n') ||
  NOT_NEEDED;

const plain = text =>
  String(text || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .trim();

// Why the name typed cannot go in the list; '' when it can.
export const pieceProblem = (value, name, index = -1) => {
  const text = cleanName(name);
  if (!text) return 'empty';
  // The list is also read as text: these would say the opposite.
  if (assemblyVerdict(text).mode === 'no' || /^sim\b/i.test(text))
    return 'name';
  const same = servicePieces(value).some(
    (piece, at) => at !== index && plain(piece.name) === plain(text)
  );
  return same ? 'repeated' : '';
};

// What the client has now, to know if there is anything to take out.
export const hasServices = values =>
  SERVICES.some(({ key, kind }) =>
    kind === 'count'
      ? Number(values[key]) > 0
      : servicePieces(values[key]).length > 0
  );
export const servicesInWords = values =>
  SERVICES.flatMap(({ key, kind, label, noun }) => {
    if (kind === 'count')
      return Number(values[key]) > 0 ? [`${label}: ${values[key]}`] : [];
    const pieces = servicePieces(values[key]);
    return pieces.length
      ? [
          `${noun.charAt(0).toUpperCase()}${noun.slice(1)}: ${pieces.map(pieceText).join(', ')}`,
        ]
      : [];
  });

// The answer of the question becomes the new values, by profile key.
// ask: { kind: count | add | edit | remove | none | clear, key, index }
export const applyService = (values, ask, answer = {}) => {
  const { kind, key, index } = ask;
  if (kind === 'clear')
    return Object.fromEntries(
      SERVICES.map(item => [item.key, item.kind === 'count' ? 0 : NOT_NEEDED])
    );
  if (kind === 'count')
    return {
      [key]: Math.min(
        Math.max(Math.trunc(Number(answer.count)) || 0, 0),
        MAX_HELPERS
      ),
    };
  if (kind === 'none') return { [key]: NOT_NEEDED };
  const pieces = servicePieces(values[key]);
  const piece = {
    name: cleanName(answer.name),
    quantity: Math.max(Math.trunc(Number(answer.quantity)) || 1, 1),
  };
  if (kind === 'add') pieces.push(piece);
  if (kind === 'edit') pieces.splice(index, 1, piece);
  if (kind === 'remove') pieces.splice(index, 1);
  return { [key]: writeList(pieces) };
};

// From the profile to the contract: "Não precisa" is an empty list there.
export const toContract = (key, value) => {
  if (serviceOf(key).kind === 'count') return Number(value) || 0;
  return assemblyVerdict(value).mode === 'no' ? '' : String(value || '');
};
