import { signKey } from 'dashboard/composables/useRottaCalendarAlerts';
import { listKey } from 'dashboard/helper/rottaCubage';
import { paymentView } from 'dashboard/helper/rottaPayments';

// The invented clients of the tour (NewsStage.vue). No real name, address or
// value goes in here.
const dayFrom = days => new Date(Date.now() + days * 86400000);
const iso = days => dayFrom(days).toISOString();
export const today = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'America/Sao_Paulo',
}).format(new Date());

export const waiting = {
  id: 1,
  name: 'Ana Exemplo',
  doc: 'contract',
  level: 'waiting',
  over: false,
  can_remind: true,
  sent_at: iso(-1),
  deadline_at: iso(3),
};
// The contract that has just gone out, in the window of the document.
export const justSent = {
  state: 'sent',
  sent_at: iso(0),
  deadline_at: iso(5),
  signers: [{ role: 'customer', status: 'pending', phone: '5511900000000' }],
};
// The PDF a client signed by GOV.BR and sent back in the conversation.
export const outside = {
  papers: [
    {
      message_id: 1,
      name: 'contrato-assinado.pdf',
      sent_at: iso(0),
      signature: 'gov',
    },
  ],
};
export const expired = {
  id: 2,
  name: 'Bruno Exemplo',
  doc: 'inventory',
  level: 'expired',
  over: false,
  driver_signed: true,
  can_remind: false,
  sent_at: iso(-6),
  deadline_at: iso(-3),
};
export const finished = {
  id: 3,
  name: 'Carla Exemplo',
  origin: 'São Paulo - SP',
  destination: 'Curitiba - PR',
  proof: { quote: 'Já descarregamos tudo', said_by: 'equipe' },
  signing: [],
  finish: {
    ready: true,
    delivered: true,
    delivery_on: today,
    paid: true,
    total: 4000,
    remaining: 0,
    parcels: 3,
    paid_parcels: 3,
    contract: 'signed',
    inventory: 'signed',
  },
};
const dayOf = days =>
  new Date(Date.parse(today) + days * 86400000).toISOString().slice(0, 10);
const crewPart = (place, role, days, extra) => ({
  id: 4,
  name: 'Davi Exemplo',
  place,
  role,
  kind: place === 'origin' ? 'pickup' : 'delivery',
  day: dayOf(days),
  days,
  city: place === 'origin' ? 'Santos - SP' : 'Curitiba - PR',
  ...extra,
});
export const crew = [
  crewPart('origin', 'helper', 2, { count: 2 }),
  crewPart('origin', 'fitter', 2, { items: ['Guarda-roupa', 'Cama box'] }),
  crewPart('destination', 'helper', 5, { count: 2 }),
];
export const checks = {
  [signKey(expired)]: { deadline_at: iso(3), people: [] },
};

const items = [
  { quantity: 1, name: 'Geladeira' },
  { quantity: 1, name: 'Sofá' },
  { quantity: 12, name: 'Caixas' },
];
export const quotes = [
  {
    code: 'B',
    at: iso(-1),
    value: 5980,
    transport_only: 5380,
    cubage: 19.8,
    items,
    services: [],
    kind: 'material',
    previous_code: 'A',
    changes: ['➕ Incluiu: Máquina de lavar', '🔄 Caixas: 10 → 12'],
    message_id: 2,
    conversation_id: 1,
  },
  {
    code: 'A',
    at: iso(-5),
    value: 5600,
    transport_only: 5000,
    cubage: 18.6,
    items: items.slice(0, 2),
    services: [],
    changes: [],
    message_id: 1,
    conversation_id: 1,
  },
];

const inMonths = iso(110).slice(0, 7);
export const future = {
  conversation_id: 1,
  customer_name: 'Davi Exemplo',
  date: `${inMonths}-01`,
  precision: 'month',
  said: 'só daqui uns meses, quando acabar a escola',
  source: 'client',
  status: 'active',
  next_kind: 'touch',
  next_at: new Date(
    Date.parse(`${inMonths}-01T13:00:00Z`) - 45 * 86400000
  ).toISOString(),
  touch: 0,
};

// The move profile, with a list the "Recalcular" of the example measures bigger.
const dayMonth = days => {
  const [, month, day] = iso(days).slice(0, 10).split('-');
  return `${day}/${month}`;
};
const list = [
  '• [1] Geladeira duplex',
  '• [1] Guarda-roupa casal 6 portas',
  '• [1] Cama box queen',
  '• [1] Sofá retrátil 3 lugares',
  '• [1] Mesa de jantar 6 lugares',
  '• [6] Cadeiras',
  '• [1] Moto Honda CG 160',
  '• [30] Caixas',
].join('\n');
export const contact = {
  name: 'Marina Exemplo',
  custom_attributes: {
    rotta_move_profile: {
      origin: 'Santos/SP',
      destination: 'Curitiba/PR',
      origin_address: 'Rua das Flores, 120, Centro, Santos/SP',
      destination_address: 'Avenida do Exemplo, 450, apto 12, Curitiba/PR',
      move_date: dayMonth(11),
      collection_window: `coleta entre ${dayMonth(10)} e ${dayMonth(12)}`,
      budget_value: 'R$ 6.200,00',
      driver_value: '',
      items: list,
      helpers_origin: 2,
      helpers_destination: 2,
      disassembly_items: 'Não precisa',
      assembly_items: 'Não precisa',
      observations: '',
    },
  },
};
export const profileDemo = {
  quote: {
    found: true,
    code: 'EXEMPLO',
    updated_at: iso(-2),
    cubage: 17.4,
    priced_cubage: 17.4,
    vehicle: 'VUC',
    km: 480,
    with_services: 6200,
    transport_only: 5600,
    item_cubage: [],
  },
  check: {
    m3: 19.8,
    vehicle: 'Caminhão 3/4',
    list_key: listKey(list),
    items: [
      {
        name: 'Guarda-roupa casal 6 portas',
        quantity: 1,
        m3: 2.67,
        source: 'table',
      },
      {
        name: 'Moto Honda CG 160',
        quantity: 1,
        m3: 2.03,
        source: 'ai',
        doubt: true,
      },
    ],
  },
};

// "Precisa de uma pessoa": who waits, and what the team answers.
const need = {
  category: 'duvida_comercial',
  excerpt: 'Vocês levam a minha moto junto?',
  message_id: 1,
  applied_at: iso(-0.05),
};
const chatOf = info => ({
  id: 1,
  labels: ['caio-atencao'],
  messages: [],
  additional_attributes: { rotta_caio_attention: info },
});
export const inNeed = {
  name: 'Carla Exemplo',
  last: need.excerpt,
  chat: chatOf(need),
  reply: 'Levamos sim, Carla! Me manda uma foto do documento dela?',
};

// The driver's WhatsApp group, with the value already agreed.
export const groupContact = {
  name: 'Marina Exemplo',
  custom_attributes: {
    rotta_move_profile: {
      origin: 'Santos/SP',
      destination: 'Curitiba/PR',
      driver_value: '3500',
    },
  },
};
// The same move on top of the document's window, where the value is changed.
export const passContact = { ...groupContact, id: 'exemplo' };
export const passFreight = {
  id: 'exemplo-1',
  code: 'exemplo1',
  status: 'active',
  collection_date: dayFrom(7).toISOString().slice(0, 10),
  delivery_date: dayFrom(14).toISOString().slice(0, 10),
  payments: { total: 6000, stages: [] },
  docs: {},
};

// The contract being made in the chat.
// A client whose first move is done and who is moving again.
const doneDoc = { state: 'signed', signers: [] };
const firstMove = {
  id: 'exemplo-1',
  code: 'exemplo1',
  status: 'active',
  collection_date: '2026-06-10',
  docs: { contract: doneDoc, service_order: doneDoc, inventory: doneDoc },
};
const missingDoc = { state: 'missing', signers: [] };
const secondMove = {
  id: 'exemplo-2',
  code: 'exemplo2',
  number: 2,
  status: 'active',
  docs: {
    contract: missingDoc,
    service_order: missingDoc,
    inventory: missingDoc,
  },
};
const mover = freights => ({
  name: 'Marina Exemplo',
  custom_attributes: { rotta_hub: { linked: true, freights } },
});
export const moves = {
  one: mover([firstMove]),
  two: mover([secondMove, firstMove]),
  info: { number: 1, since: today },
  docs: [
    { key: 'contract', name: 'Contrato' },
    { key: 'service_order', name: 'Ordem de serviço' },
    { key: 'inventory', name: 'Inventário' },
  ].map(item => ({ ...item, text: 'Tudo assinado', doc: doneDoc })),
  picked: new Set(['contract', 'service_order', 'inventory']),
};

export const document = {
  driver: {
    driverCost: 'R$ 3.500,00',
    driverName: 'JOÃO EXEMPLO DA SILVA',
    driverPhone: '(11) 90000-0000',
    driverDocument: '529.982.247-25',
    driverCNH: '01234567890',
    driverCategory: 'E',
    driverValidity: '2031-05-10',
    driverRNTRC: '012345678',
    vehiclePlate: 'ABC1D23',
    vehicleModel: 'VOLVO FH',
  },
  form: {
    name: 'MARINA EXEMPLO DA SILVA',
    document: '000.000.000-00',
    phone: '(11) 90000-0000',
    birthDate: '1988-03-14',
    originAddress: 'Rua das Flores, 100, Centro, São Paulo - SP',
    destinationAddress: 'Av. Brasil, 200, Centro, Curitiba - PR',
    collectionDate: '2027-02-10',
    collectionWindow: 'do dia 9 ao 14',
    deliveryDate: '2027-02-20',
    freightValue: 'R$ 4.500,00',
    helpersOrigin: 2,
    helpersDestination: 2,
    disassemblyItems: '1 guarda-roupa',
    inventoryRaw: '1 geladeira\n1 sofá\n10 caixas',
  },
  checks: {
    originAddress: { status: 'ok', note: 'client' },
    destinationAddress: { status: 'check', note: 'team' },
    collectionDate: { status: 'ok', note: 'scheduled' },
  },
  contact: { name: 'Marina Exemplo', phone_number: '+5511900000000' },
  move: { from: 'Curitiba', to: 'Cuiabá' },
  emails: {
    saved: ['contratos@exemplo.com.br'],
    known: ['equipe@exemplo.com.br'],
    saving: false,
  },
  identity: {
    state: 'ok',
    rows: ['name', 'document'].map(key => ({
      who: 'customer',
      key,
      read: 'x',
      same: true,
    })),
  },
  papers: [
    {
      id: 'cnh',
      who: 'customer',
      name: 'CNH',
      url: '',
      reading: {
        status: 'read',
        kind: 'cnh',
        notes: [],
        fields: [
          { key: 'name', label: 'Nome', value: 'MARINA EXEMPLO DA SILVA' },
          { key: 'birthDate', label: 'Nascimento', value: '1988-03-14' },
        ],
      },
    },
  ],
  review: {
    files: [],
    signers: [
      {
        role: 'customer',
        name: 'MARINA EXEMPLO DA SILVA',
        phone: '11900000000',
      },
    ],
  },
};

const receiptPicture = `data:image/svg+xml,${encodeURIComponent(
  '<svg xmlns="http://www.w3.org/2000/svg" width="120" height="120"><rect width="120" height="120" fill="#fff"/><rect x="14" y="14" width="26" height="26" rx="6" fill="#0b2446"/><rect x="14" y="54" width="60" height="7" rx="3" fill="#9aa3ad"/><rect x="14" y="68" width="84" height="12" rx="4" fill="#1d2733"/><rect x="14" y="92" width="92" height="6" rx="3" fill="#cfd5db"/><rect x="14" y="104" width="70" height="6" rx="3" fill="#cfd5db"/></svg>'
)}`;
export const receipts = {
  sinal: [
    {
      id: 1,
      message_id: 1,
      kind: 'image',
      thumb: receiptPicture,
      amount: 1000,
      paid_on: iso(-5),
    },
  ],
};
export const receiptsView = paymentView(
  {
    custom_attributes: {
      rotta_payments: {
        freights: {
          'exemplo-1': {
            stages: { sinal: { source: { kind: 'comprovante' } } },
          },
        },
      },
    },
  },
  {
    id: 'exemplo-1',
    status: 'active',
    docs: { contract: { state: 'signed' } },
    payments: {
      total: 5000,
      stages: [
        {
          key: 'sinal',
          percent: 20,
          amount: 1000,
          paid: true,
          paid_at: iso(-5),
        },
        { key: 'coleta', percent: 40, amount: 2000, paid: false },
        { key: 'entrega', percent: 40, amount: 2000, paid: false },
      ],
    },
  }
);

export const partPaid = {
  content:
    'Hub Rotta · Parcela da coleta: entraram R$ 1.000,00, faltam R$ 600,00 · comprovante lido pela IA',
  attributes: {
    rottaHub: {
      kind: 'payment_partial',
      doc: 'payment',
      state: 'partial',
      stage: 'coleta',
      amount: 1000,
      freightId: 'exemplo-1',
    },
  },
};

// What the conversation shows, one of each subject.
export const notes = [
  {
    content: 'Hub Rotta · Contrato assinado pelo cliente',
    attributes: {
      rottaHub: {
        kind: 'document',
        doc: 'contract',
        state: 'signed',
        freightId: 'exemplo-1',
      },
    },
  },
  {
    content: 'Hub Rotta · Sinal pago · R$ 1.100,00 · comprovante lido pela IA',
    attributes: {
      rottaHub: {
        kind: 'payment',
        doc: 'payment',
        state: 'paid',
        amount: 1100,
        freightId: 'exemplo-1',
      },
    },
  },
  {
    content: 'Calendário · Coleta agora em 12/01/2027 (antes 10/01/2027)',
    attributes: {},
  },
];

// The deposit is paid and the total of the move goes up.
const parcel = (key, name, icon, percent, due, paid = false) => ({
  key,
  name,
  icon,
  percent,
  due,
  paid,
  received: paid ? due : 0,
});
export const payments = {
  total: 4000,
  received: 800,
  stages: [
    parcel('sinal', 'Sinal', 'i-lucide-signature', 20, 800, true),
    parcel('coleta', 'Coleta', 'i-lucide-truck', 40, 1600),
    parcel('entrega', 'Entrega', 'i-lucide-house', 40, 1600),
  ],
};

// "Mesma mudança": the husband came to close what the wife asked the price of.
const wife = {
  contact_id: 9001,
  name: 'Ana Exemplo',
  conversation_id: 9002,
  role: 'quoted',
  state: 'confirmed',
  relation: 'esposa',
  stage: 'Orçamento feito',
  move: {
    price: 4850,
    route: 'Santo André/SP para Curitiba/PR',
    date: '18/01/2027',
    lacking: ['endereço de coleta', 'contrato'],
  },
};
// The card shows nothing for a contact without id.
export const linkedContact = { ...contact, id: 9003 };
export const linked = [wife];
export const linkedDoubt = [{ ...wife, state: 'doubt', why: 'nome' }];
// The one who goes on with the move, called by the assistant.
export const linkedNext = [
  {
    ...wife,
    contact_id: 9004,
    name: 'Marcos Exemplo',
    role: 'came',
    relation: null,
    source: 'passou_numero',
    steps: [
      ['ligar', 'done', 'As duas conversas agora se conhecem'],
      ['orcamento', 'done', 'O último orçamento R$ 4.850,00 agora vale'],
      ['perfil', 'done', '9 campos levados para o perfil de Marcos'],
      ['etiqueta', 'done', 'O acompanhamento segue só com Marcos'],
      ['caio', 'done', 'Marcos está em Caio Atenção para acompanhar'],
      ['leitura', 'doing'],
      ['chamada', 'waiting'],
    ].map(([key, state, detail]) => ({ key, state, detail })),
  },
];
export const linkedDone = [
  {
    ...linkedNext[0],
    steps: linkedNext[0].steps.map(step => ({ ...step, state: 'done' })),
    brief: {
      text: 'Ana pediu o orçamento e passou o atendimento ao esposo. Marcos tirou a cama e as caixas e prefere o dia 18 à tarde.',
      missing: ['Endereço de coleta', 'Documento para o contrato'],
    },
  },
];

// Who went up to read, with two new messages waiting below.
export const reading = [
  { text: 'Bom dia! Queria um orçamento de mudança.', at: '09:12' },
  {
    text: 'Bom dia, Marina! De qual cidade para qual?',
    at: '09:13',
    ours: true,
  },
  {
    text: 'De Campinas para Recife, apartamento de dois quartos.',
    at: '09:15',
  },
  { text: 'Combinado, já vou montar a sua lista.', at: '09:16', ours: true },
];

// Who signed, paid the deposit and gave up.
export const gone = {
  info: {
    received: 1000,
    waiting: ['inventário'],
    signed: ['contrato'],
    advice: {
      data: {
        money: 'refund',
        why: 'Pelo contrato, com 7 dias úteis ou mais antes da coleta, o sinal é devolvido. Faltam 18.',
      },
    },
  },
  freight: {
    status: 'canceled',
    cancellation: {
      at: '2026-12-27T15:00:00Z',
      by: 'Caio',
      reason: 'data',
      money: 'refund',
      amount: 1000,
      refunded_on: null,
    },
  },
};

// The client's document has arrived and nobody made the contract yet.
export const paperChat = {
  id: -1,
  labels: ['orcamento-feito'],
  additional_attributes: {
    rotta_client_paper: { message_ids: [1], kind: 'cnh' },
  },
  meta: { sender: { id: 9001, name: 'Marina Exemplo', custom_attributes: {} } },
};
