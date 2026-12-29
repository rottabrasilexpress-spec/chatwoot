// What each document asks for, how it is typed and what counts as filled.
// The hub has the last word (api/integrations/chatwoot/documents); this only
// makes the window answer at once.
import { formatCpf, formatWhatsapp } from '../RottaHub/inventoryDocs';

export const DOC_TYPES = {
  contract: {
    name: 'Contrato',
    the: 'o contrato',
    icon: 'i-lucide-file-signature',
    who: 'O cliente assina.',
  },
  inventory: {
    name: 'Inventário',
    the: 'o inventário',
    icon: 'i-lucide-clipboard-list',
    who: 'O cliente e o motorista assinam.',
  },
  service_order: {
    name: 'Ordem de serviço',
    the: 'a ordem de serviço',
    icon: 'i-lucide-truck',
    who: 'O motorista assina.',
  },
};

const ALL = ['contract', 'inventory', 'service_order'];
const DRIVER = ['inventory', 'service_order'];
const DRIVER_VALUE_HINT =
  'Vale também para o perfil, o Financeiro e o nome do grupo.';

// check: the row of the AI reading that says how sure the chat is of it.
export const FIELD_GROUPS = [
  {
    key: 'client',
    title: 'Cliente',
    icon: 'i-lucide-user-round',
    fields: [
      { key: 'name', label: 'Nome completo', types: ALL, required: ALL },
      {
        key: 'document',
        label: 'CPF ou CNPJ',
        kind: 'cpf',
        types: ALL,
        required: ['contract'],
      },
      {
        key: 'phone',
        label: 'WhatsApp',
        kind: 'phone',
        types: ['contract', 'inventory'],
        required: ['contract', 'inventory'],
      },
      {
        key: 'birthDate',
        label: 'Nascimento',
        kind: 'date',
        types: ['contract'],
        optional: true,
      },
    ],
  },
  {
    key: 'move',
    title: 'Mudança',
    icon: 'i-lucide-map-pin',
    fields: [
      {
        key: 'originAddress',
        label: 'Coleta em',
        kind: 'address',
        types: ALL,
        required: ['contract'],
        check: 'origin_address',
        tone: 'pickup',
      },
      {
        key: 'destinationAddress',
        label: 'Entrega em',
        kind: 'address',
        types: ALL,
        required: ['contract'],
        check: 'destination_address',
        tone: 'delivery',
      },
      {
        key: 'collectionDate',
        label: 'Dia da coleta',
        kind: 'date',
        types: ALL,
        check: 'collection_date',
      },
      // Kept in the move profile, not in the hub.
      {
        key: 'collectionWindow',
        label: 'Janela de coleta',
        kind: 'window',
        types: ['contract'],
        optional: true,
        check: 'collection_window',
        placeholder: 'Ex.: do dia 15 ao 19',
      },
      {
        key: 'collectionTime',
        label: 'Horário da coleta',
        kind: 'time',
        types: ['service_order'],
      },
      {
        key: 'deliveryDate',
        label: 'Entrega prevista',
        kind: 'date',
        types: ['contract'],
        check: 'delivery_date',
      },
      {
        key: 'freightValue',
        label: 'Valor do contrato',
        kind: 'money',
        types: ['contract'],
        required: ['contract'],
        check: 'freight_value',
      },
      {
        key: 'driverCost',
        label: 'Valor do motorista',
        kind: 'money',
        types: ['service_order'],
        hint: DRIVER_VALUE_HINT,
      },
    ],
  },
  {
    key: 'services',
    title: 'Serviços',
    icon: 'i-lucide-wrench',
    types: ['contract'],
    check: 'services',
    fields: [
      {
        key: 'helpersOrigin',
        label: 'Ajudantes na coleta',
        kind: 'count',
        types: ['contract'],
        optional: true,
      },
      {
        key: 'helpersDestination',
        label: 'Ajudantes na entrega',
        kind: 'count',
        types: ['contract'],
        optional: true,
      },
      {
        key: 'disassemblyItems',
        label: 'Desmontar na coleta',
        kind: 'lines',
        types: ['contract'],
        optional: true,
        placeholder: 'Um móvel por linha. Vazio = sem desmontagem.',
      },
      {
        key: 'assemblyItems',
        label: 'Montar na entrega',
        kind: 'lines',
        types: ['contract'],
        optional: true,
        placeholder: 'Um móvel por linha. Vazio = sem montagem.',
      },
    ],
  },
  {
    key: 'terms',
    title: 'Tipo e seguro',
    icon: 'i-lucide-shield-check',
    types: ['contract'],
    fields: [
      {
        key: 'serviceModality',
        label: 'Tipo de transporte',
        kind: 'choice',
        types: ['contract'],
        optional: true,
        options: [
          { value: 'aproveitamento', label: 'Compartilhado' },
          { value: 'exclusivo', label: 'Exclusivo' },
        ],
      },
      {
        key: 'insuranceContracted',
        label: 'Seguro contratado',
        kind: 'toggle',
        types: ['contract'],
        optional: true,
      },
      {
        key: 'insuranceDeclaredValue',
        label: 'Valor declarado',
        kind: 'money',
        types: ['contract'],
        required: ['contract'],
        onlyWith: 'insuranceContracted',
      },
    ],
  },
  {
    key: 'driver',
    title: 'Motorista',
    icon: 'i-lucide-truck',
    types: DRIVER,
    fields: [
      // Asked when the inventory is made, though it is not printed on it.
      {
        key: 'driverCost',
        label: 'Valor do motorista',
        kind: 'money',
        types: ['inventory'],
        required: ['inventory'],
        placeholder: 'Quanto ele vai receber',
        hint: `${DRIVER_VALUE_HINT} Não sai no inventário.`,
      },
      {
        key: 'driverName',
        label: 'Nome completo',
        types: DRIVER,
        required: DRIVER,
      },
      {
        key: 'driverPhone',
        label: 'WhatsApp',
        kind: 'phone',
        types: DRIVER,
        required: DRIVER,
      },
      { key: 'driverDocument', label: 'CPF', kind: 'cpf', types: DRIVER },
      { key: 'driverCNH', label: 'Número da CNH', types: DRIVER },
      { key: 'driverCategory', label: 'Categoria', types: DRIVER },
      {
        key: 'driverValidity',
        label: 'Validade da CNH',
        kind: 'date',
        types: ['inventory'],
      },
      { key: 'driverRNTRC', label: 'RNTRC (ANTT)', types: DRIVER },
      { key: 'vehiclePlate', label: 'Placa', types: DRIVER },
      { key: 'vehicleModel', label: 'Veículo', types: DRIVER },
    ],
  },
  {
    key: 'items',
    title: 'Lista de itens',
    icon: 'i-lucide-package',
    check: 'items',
    fields: [
      {
        key: 'inventoryRaw',
        label: 'Itens da mudança',
        kind: 'items',
        types: ALL,
        required: ['contract'],
        placeholder: 'Um item por linha. Ex.: 1 geladeira',
      },
    ],
  },
];

export const groupsFor = type =>
  FIELD_GROUPS.map(group => ({
    ...group,
    fields: group.fields.filter(field => field.types.includes(type)),
  })).filter(
    group => group.fields.length && (!group.types || group.types.includes(type))
  );

export const fieldsFor = type => groupsFor(type).flatMap(item => item.fields);

const digits = value => String(value ?? '').replace(/\D/g, '');

export const isoDay = value => {
  const text = String(value || '');
  const br = text.match(/^(\d{2})\/(\d{2})\/(\d{4})$/);
  if (br) return `${br[3]}-${br[2]}-${br[1]}`;
  return text.match(/^\d{4}-\d{2}-\d{2}/)?.[0] || '';
};

export const brDay = value => {
  const match = isoDay(value).match(/^(\d{4})-(\d{2})-(\d{2})$/);
  return match ? `${match[3]}/${match[2]}/${match[1]}` : '';
};

// Typed as on a bank app: the digits push the cents to the left.
export const formatMoney = value => {
  const cents = Number(digits(value).slice(0, 11));
  if (!cents) return '';
  return `R$ ${(cents / 100).toLocaleString('pt-BR', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })}`;
};

const formatIdentity = value => {
  const plain = digits(value);
  if (plain.length === 14)
    return plain.replace(
      /(\d{2})(\d{3})(\d{3})(\d{4})(\d{2})/,
      '$1.$2.$3/$4-$5'
    );
  return formatCpf(value);
};

export const countItems = value =>
  String(value || '')
    .split(/\r?\n/)
    .filter(line => /\p{L}/u.test(line)).length;

// As the window shows and edits it.
export const toField = (field, value) => {
  if (field.kind === 'date') return isoDay(value);
  if (field.kind === 'money') return formatMoney(value);
  if (field.kind === 'phone') return formatWhatsapp(value);
  if (field.kind === 'cpf') return formatIdentity(value);
  if (field.kind === 'count') return Number(value) || 0;
  if (field.kind === 'toggle') return value === true || value === 'true';
  if (field.kind === 'choice') return value || field.options[0].value;
  return String(value ?? '');
};

export const formValues = (type, record = {}) =>
  Object.fromEntries(
    fieldsFor(type).map(field => [field.key, toField(field, record[field.key])])
  );

const same = (field, left, right) => {
  if (field.kind === 'lines' || field.kind === 'items') {
    const plain = value =>
      String(value ?? '')
        .split(/\r?\n/)
        .map(line => line.replace(/\s+/g, ' ').trim())
        .filter(Boolean)
        .join('\n');
    return plain(left) === plain(right);
  }
  return String(left ?? '').trim() === String(right ?? '').trim();
};

export const changedKeys = (type, form, stored) =>
  fieldsFor(type)
    .filter(field => !same(field, form[field.key], stored[field.key]))
    .map(field => field.key);

// Naming (or taking out) the furniture also says whether the service exists.
const SERVICE_COUNT = {
  disassemblyItems: 'disassemblyOrigin',
  assemblyItems: 'assemblyDestination',
};
export const valuesToSave = (form, keys, record = {}) => {
  const values = Object.fromEntries(keys.map(key => [key, form[key]]));
  Object.entries(SERVICE_COUNT).forEach(([list, count]) => {
    if (!keys.includes(list)) return;
    values[count] = countItems(form[list])
      ? Math.max(Number(record[count]) || 0, 1)
      : 0;
  });
  return values;
};

// The hub counts a service nobody named the furniture of: it prints "1
// Montadores" and the list on the screen is empty.
export const unnamedServices = (form, record = {}) =>
  Object.entries(SERVICE_COUNT)
    .filter(
      ([list, count]) => Number(record[count]) > 0 && !countItems(form[list])
    )
    .map(([list]) => list);

export const PROBLEM = {
  missing: 'Falta preencher',
  short_name: 'Falta o sobrenome',
  identity: 'Número incompleto',
  phone: 'Número incompleto',
  order: 'Antes da coleta',
};

// What is wrong with one field now; '' when it is fine.
export const problemOf = (type, field, form) => {
  const value = form[field.key];
  if (field.onlyWith && !form[field.onlyWith]) return '';
  const empty =
    field.kind === 'items' ? !countItems(value) : !String(value || '').trim();
  if (empty) return field.optional ? '' : 'missing';
  if (['name', 'driverName'].includes(field.key))
    return String(value).trim().split(/\s+/).length < 2 ? 'short_name' : '';
  if (field.kind === 'cpf')
    return [11, 14].includes(digits(value).length) ? '' : 'identity';
  if (field.kind === 'phone')
    return [10, 11].includes(digits(value).length) ? '' : 'phone';
  if (
    field.key === 'deliveryDate' &&
    form.collectionDate &&
    value < form.collectionDate
  )
    return 'order';
  return '';
};

// Fields that hold the PDF back.
export const holdsBack = (type, form) =>
  fieldsFor(type).filter(
    field =>
      field.required?.includes(type) && problemOf(type, field, form) !== ''
  );

// ClickSign's steps as the agent reads them, in the order they happen.
export const SEND_STEPS = [
  {
    key: 'preparando',
    label: 'Conferindo tudo pela última vez',
    done: 'Tudo conferido',
  },
  {
    key: 'salvando_pdf_original',
    label: 'Guardando o PDF',
    done: 'PDF guardado',
  },
  {
    key: 'criando_envelope',
    label: 'Abrindo o envio na ClickSign',
    done: 'Envio aberto na ClickSign',
  },
  {
    key: 'enviando_documento',
    label: 'Mandando o documento',
    done: 'Documento na ClickSign',
  },
  {
    key: 'cadastrando_signatarios',
    label: 'Colocando quem assina',
    done: 'Quem assina está certo',
  },
  {
    key: 'configurando_requisitos',
    label: 'Marcando onde assinar',
    done: 'Lugar da assinatura marcado',
  },
  {
    key: 'ativando_envelope',
    label: 'Mandando o link pelo WhatsApp',
    done: 'Link enviado pelo WhatsApp',
  },
];

export const stepIndex = progress => {
  if (!progress) return 0;
  if (progress.job === 'completed') return SEND_STEPS.length;
  if (progress.job === 'preparing') return 0;
  // In the queue, or on a step this list does not show: the first of the hub.
  return Math.max(
    SEND_STEPS.findIndex(step => step.key === progress.step),
    1
  );
};

// The last day to sign, counted from today in São Paulo.
export const deadlineDay = (days, now = Date.now()) =>
  new Intl.DateTimeFormat('pt-BR', {
    timeZone: 'America/Sao_Paulo',
    weekday: 'long',
    day: '2-digit',
    month: '2-digit',
  }).format(new Date(now + days * 86400000));
