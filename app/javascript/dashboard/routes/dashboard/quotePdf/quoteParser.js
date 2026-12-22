// Lê o orçamento colado (o texto que a calculadora manda pelo WhatsApp, ou
// uma versão editada à mão) e devolve os dados que o PDF precisa.
//
// O formato principal é o do nó "Redigir orçamento final aprovado" da
// calculadora no n8n: blocos ╭─╮ com IDENTIFICAÇÃO, ROTA E ATENDIMENTO,
// INVESTIMENTO, SERVIÇOS, INVENTÁRIO e DADOS OFICIAIS. Também aceita o texto
// da calculadora do RottaWoot ("Opção 1 — ...", "Valor: R$ 1234.56") e
// variações escritas à mão: paradas, mais de uma origem ou destino, uma só
// opção, serviços não contratados e itens em vários formatos.

import { splitFinanceSignature } from 'dashboard/helper/rottaFinanceSignature';

// Emojis, seletores de variação, junções e tons de pele.
const EMOJI =
  /\p{Extended_Pictographic}|\u{FE0E}|\u{FE0F}|\u{200D}|\u{20E3}|[\u{1F3FB}-\u{1F3FF}]/gu;
const BOX_DRAWING = /[─-╿]/g;
const SEPARATOR = /^[-_=.·•\s]+$/;
const ROUTE_ARROW = /\s*(?:→|->|=>|➡|⟶|➔)\s*/;

export const fold = value =>
  String(value ?? '')
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toUpperCase()
    .replace(/\s+/g, ' ')
    .trim();

export const cleanLine = raw =>
  String(raw ?? '')
    .replace(/\[([^\]]+)\]\((?:https?:|mailto:)[^)]*\)/g, '$1')
    .replace(EMOJI, ' ')
    .replace(BOX_DRAWING, ' ')
    .replace(/[*~`]+/g, '')
    .replace(/(^|\s)_([^_]+)_(?=\s|$)/g, '$1$2')
    .replace(/\s+/g, ' ')
    .trim();

const SECTIONS = {
  IDENTIFICACAO: 'client',
  'DADOS DO CLIENTE': 'client',
  'ROTA E ATENDIMENTO': 'route',
  ROTA: 'route',
  TRAJETO: 'route',
  'DADOS DA MUDANCA': 'route',
  INVESTIMENTO: 'investment',
  'OPCOES DE INVESTIMENTO': 'investment',
  'OPCAO DE INVESTIMENTO': 'investment',
  VALORES: 'investment',
  SERVICOS: 'services',
  'SERVICOS CONSIDERADOS': 'services',
  'SERVICOS INCLUSOS': 'services',
  INVENTARIO: 'inventory',
  ITENS: 'inventory',
  'LISTA DE ITENS': 'inventory',
  'LISTA DE MOVEIS': 'inventory',
  'ITENS DA MUDANCA': 'inventory',
  MOVEIS: 'inventory',
  'DADOS OFICIAIS': 'company',
  CONTATO: 'company',
  CONTATOS: 'company',
  OBSERVACOES: 'notes',
  OBSERVACAO: 'notes',
  CONDICOES: 'notes',
  'CONDICOES GERAIS': 'notes',
};

const KEY_RULES = [
  [/^(NOME( DO CLIENTE)?|CLIENTE)$/, 'client'],
  [
    /^(ORIGEM|ENDERECO DE ORIGEM|ENDERECO DE COLETA|LOCAL DE COLETA|SAIDA)( \d+)?$/,
    'origin',
  ],
  [
    /^(DESTINO|ENDERECO DE DESTINO|ENDERECO DE ENTREGA|LOCAL DE ENTREGA|CHEGADA)( \d+)?$/,
    'destination',
  ],
  [/^(PARADAS?|PONTOS? INTERMEDIARIOS?|ESCALA)( \d+)?$/, 'stop'],
  [/^(ROTA|TRAJETO|PERCURSO)$/, 'routeLine'],
  [
    /^(COLETA|DATA|DATA DA COLETA|DATA DA MUDANCA|DATA PRETENDIDA|PREVISAO DE COLETA)$/,
    'collection',
  ],
  [
    /^(ENTREGA|PREVISAO DE ENTREGA|DATA DE ENTREGA|PRAZO DE ENTREGA)$/,
    'delivery',
  ],
  [/^MODALIDADE$/, 'modality'],
  [/^VALOR DO TRANSPORTE$/, 'transportValue'],
  [/^(VALOR|VALOR TOTAL|VALOR FINAL|PRECO|INVESTIMENTO)$/, 'value'],
  [/^(SITE|INSTAGRAM|E-?MAIL|TELEFONE|WHATSAPP|CNPJ)$/, 'company'],
  [
    /^(AJUDANTES?|MONTAGEM|DESMONTAGEM|MONTAGEM ?\/ ?DESMONTAGEM|DESMONTAGEM ?\/ ?MONTAGEM|MONTAGEM E DESMONTAGEM|EMBALAGEM|MATERIA(L|IS)|MATERIAL E EMBALAGEM|TAXA ESPECIAL|ICAMENTO|SEGURO|GUARDA[- ]MOVEIS)\b.*$/,
    'service',
  ],
  [
    /^(VALIDADE|ATENDIMENTO|FORMALIZACAO|FORMALIZACAO CONTRATUAL|PAGAMENTO|FORMA DE PAGAMENTO|RESPONSABILIDADES?|OBSERVACAO|OBSERVACOES|OBS|IMPORTANTE|GARANTIA)$/,
    'note',
  ],
  [/^(DISTANCIA|CUBAGEM.*|TEMPO.*|PESO.*)$/, 'ignore'],
];

const keyKind = key => KEY_RULES.find(([pattern]) => pattern.test(key))?.[1];

const LOWER_WORDS = new Set(['da', 'de', 'do', 'das', 'dos', 'e']);

const isShouting = text => {
  const letters = text.replace(/[^\p{L}]/gu, '');
  return letters.length > 2 && letters === letters.toUpperCase();
};

export const titleCase = text =>
  text
    .toLowerCase()
    .split(' ')
    .map((word, index) =>
      index > 0 && LOWER_WORDS.has(word)
        ? word
        : word.charAt(0).toUpperCase() + word.slice(1)
    )
    .join(' ');

export const sentenceCase = text => {
  const value = String(text ?? '').trim();
  if (!value || !isShouting(value)) return value;
  const lower = value.toLowerCase();
  return lower.charAt(0).toUpperCase() + lower.slice(1);
};

const lowerFirst = text =>
  /^[A-ZÀ-Ú][a-zà-ú]/.test(text)
    ? text.charAt(0).toLowerCase() + text.slice(1)
    : text;

export const joinWithAnd = parts =>
  parts.length < 2
    ? parts.join('')
    : `${parts.slice(0, -1).join(', ')} e ${parts[parts.length - 1]}`;

// "R$ 4.061,23", "R$ 4061.23", "R$ 4.061" e "R$4061,2" viram número.
export const parseMoney = text => {
  const match = String(text ?? '').match(/R\$\s*([\d.,]*\d)/i);
  if (!match) return null;
  let digits = match[1];
  if (digits.includes(',')) {
    digits = digits.replace(/\./g, '').replace(',', '.');
  } else if (/\.\d{1,2}$/.test(digits)) {
    digits = digits.replace(/\.(?=.*\.)/g, '');
  } else {
    digits = digits.replace(/\./g, '');
  }
  const value = Number(digits);
  return Number.isFinite(value) ? Math.round(value * 100) / 100 : null;
};

const parseInstallments = cleaned => {
  const count = Number(cleaned.match(/(\d{1,2})\s*x/i)?.[1]);
  return count > 1 ? count : null;
};

// --- Itens -----------------------------------------------------------------

const QTY_UNIT = '(?:x|×|un\\.?|und\\.?|unid\\.?|unidades?|p[çc]s?\\.?)';

const makeItem = (qty, name) => {
  const cleanName = String(name)
    .replace(/[.;,]+$/, '')
    .trim();
  if (!cleanName) return null;
  const shown = isShouting(cleanName) ? sentenceCase(cleanName) : cleanName;
  return {
    qty: Math.max(1, Number.parseInt(qty, 10) || 1),
    name: shown.charAt(0).toUpperCase() + shown.slice(1),
  };
};

export const parseItem = line => {
  let text = line.replace(/^[•●▪◦·\-–*>]+\s*/, '').trim();
  if (!text) return null;
  let match = text.match(/^\[\s*(\d+)\s*\]\s*(.+)$/);
  if (match) return makeItem(match[1], match[2]);
  match = text.match(new RegExp(`^(\\d+)\\s*${QTY_UNIT}\\s+(.+)$`, 'i'));
  if (match) return makeItem(match[1], match[2]);
  match = text.match(/^(\d+)\s*[-–:]\s*(.+)$/);
  if (match) return makeItem(match[1], match[2]);
  match = text.match(/^\d+\s*[.)]\s+(.+)$/);
  if (match) text = match[1];
  match = text.match(/^(\d+)\s+(.+)$/);
  if (match) return makeItem(match[1], match[2]);
  match = text.match(
    new RegExp(`^(.+?)\\s*[([]\\s*(\\d+)\\s*${QTY_UNIT}?\\s*[)\\]]$`, 'i')
  );
  if (match) return makeItem(match[2], match[1]);
  match = text.match(
    new RegExp(`^(.+?)\\s*(?:[-–:]|\\bx|×)\\s*(\\d+)\\s*(?:${QTY_UNIT})?$`, 'i')
  );
  if (match) return makeItem(match[2], match[1]);
  return makeItem(1, text);
};

// --- Serviços --------------------------------------------------------------

// Os três serviços da calculadora ganham sempre o mesmo nome, venham como
// "AJUDANTES", "Ajudantes na origem" ou "Montagem no destino". Qualquer outro
// serviço ("Içamento de sofá", "Embalagem de louças") mantém o nome escrito.
const STANDARD_SERVICES = [
  [/^AJUDANTES?$/, 'Ajudantes'],
  [
    /^(MONTAGEM|DESMONTAGEM|MONTAGEM ?\/ ?DESMONTAGEM|DESMONTAGEM ?\/ ?MONTAGEM|MONTAGEM E DESMONTAGEM|DESMONTAGEM E MONTAGEM)$/,
    'Montagem/desmontagem',
  ],
  [
    /^(EMBALAGENS?|MATERIA(L|IS)|MATERIA(L|IS) (E|DE) EMBALAGEM)$/,
    'Material e embalagem',
  ],
];

const withoutPlace = key =>
  key
    .replace(/\b(?:(?:N|D)[AO]S?|EM)?\s*(ORIGEM|DESTINO)\b/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();

const serviceName = (key, label) => {
  const core = withoutPlace(key);
  const standard = STANDARD_SERVICES.find(([pattern]) => pattern.test(core));
  if (standard) return standard[1];
  const written = sentenceCase(String(label || key).trim());
  return written.charAt(0).toUpperCase() + written.slice(1);
};

const placeOf = text => {
  if (/\bORIGEM\b/.test(text)) return 'origin';
  if (/\bDESTINO\b/.test(text)) return 'destination';
  return null;
};

const actionOf = text => {
  if (/DESMONTAGEM/.test(text)) return 'desmontagem';
  if (/MONTAGEM/.test(text)) return 'montagem';
  return '';
};

const parseService = (key, value, rawLine, written) => {
  const folded = fold(value);
  const excluded =
    /❌/.test(rawLine) ||
    /NAO (CONTRATAD|INCLUS)|POR CONTA DO CLIENTE|^NAO\b|^SEM\b/.test(folded);
  const service = {
    name: serviceName(key, written),
    included: !excluded,
    origin: null,
    destination: null,
    total: null,
    amount: parseMoney(value),
  };
  const keyPlace = placeOf(key);
  const segments = value.split('|').map(segment => fold(segment));
  segments.forEach(segment => {
    const match = segment.match(/^(.*?)\s*:?\s*\[?\s*(\d+)\s*\]?$/);
    if (!match || service.amount !== null) return;
    const label = match[1].trim();
    const qty = Number(match[2]);
    const place = placeOf(label) || (label === '' ? keyPlace : null);
    if (label === 'TOTAL' || (label === '' && !keyPlace)) service.total = qty;
    else if (place)
      service[place] = { qty, action: actionOf(label) || actionOf(key) };
  });
  if (keyPlace && !service[keyPlace] && service.amount === null) {
    const qty = Number(folded.match(/\d+/)?.[0]);
    if (Number.isFinite(qty))
      service[keyPlace] = { qty, action: actionOf(key) };
  }
  return service;
};

// Dentro do bloco SERVIÇOS, qualquer linha vira serviço: "• Içamento de
// sofá: R$ 350,00", "- Plástico bolha extra", "Limpeza: não contratado".
// Subtítulos, totais e frases longas ficam de fora.
const BULLET = /^[•●▪◦·\-–*>]+\s*/;
const looseService = (line, rawLine) => {
  const text = line.replace(BULLET, '').trim();
  if (!text || text.startsWith('(') || /^(SUB)?TOTAL\b/.test(fold(text))) {
    return null;
  }
  const pair = text.match(/^([^:]{1,90}?)\s*:\s*(.*)$/);
  if (pair) {
    const value = pair[2].trim();
    return value ? parseService(fold(pair[1]), value, rawLine, pair[1]) : null;
  }
  if (text.length > 90 || /[.!?]\s/.test(text)) return null;
  const money = text.match(/^(.*?)\s*[-–—]?\s*(R\$\s*[\d.,]*\d.*)$/);
  const label = (money ? money[1] : text).replace(/[.;,]+$/, '').trim();
  return label
    ? parseService(fold(label), money ? money[2] : '', rawLine, label)
    : null;
};

const mergeServices = services => {
  const byName = new Map();
  services.forEach(service => {
    const current = byName.get(service.name);
    if (!current) {
      byName.set(service.name, { ...service });
      return;
    }
    current.included = current.included || service.included;
    current.origin = current.origin || service.origin;
    current.destination = current.destination || service.destination;
    current.total = current.total ?? service.total;
    current.amount = current.amount ?? service.amount;
  });
  return [...byName.values()].map(service => {
    if (service.total === null && service.amount === null) {
      const sum = (service.origin?.qty || 0) + (service.destination?.qty || 0);
      if (service.origin || service.destination) service.total = sum;
    }
    return service;
  });
};

// --- Rota ------------------------------------------------------------------

const routeLabel = (point, index, total, singular) => {
  if (point.number !== null) return `${singular} ${point.number}`;
  return total > 1 ? `${singular} ${index + 1}` : singular;
};

const labelRoute = (points, singular) =>
  points.map((point, index) => ({
    ...point,
    label: routeLabel(point, index, points.length, singular),
  }));

const splitList = value =>
  value
    .split(/\s*[;|]\s*/)
    .map(part => part.trim())
    .filter(Boolean);

// --- Opções ----------------------------------------------------------------

// "Ajudantes (4)" vira "4 ajudantes", como no modelo aprovado.
const describeIncludes = text => {
  const parts = text
    .split(',')
    .map(part => {
      const counted = part.trim().match(/^(.+?)\s*\((\d+)\)$/);
      return counted
        ? `${counted[2]} ${lowerFirst(counted[1])}`
        : lowerFirst(part.trim());
    })
    .filter(Boolean);
  return parts.length ? `Inclui ${joinWithAnd(parts)}` : '';
};

const describeDuties = text => {
  const parts = text
    .trim()
    .replace(/\.$/, '')
    .split(/,\s*|\s+e\s+/)
    .map(part => lowerFirst(part.trim()))
    .filter(Boolean);
  if (!parts.length) return '';
  const sentence = joinWithAnd(parts);
  return `${sentence.charAt(0).toUpperCase()}${sentence.slice(1)} por conta do cliente`;
};

const splitOptionName = text => {
  const paren = text.match(/^(.*?)\s*\((.+)\)\s*$/);
  const base = paren ? paren[1] : text;
  const name = sentenceCase(base.replace(/\s*[-–—:]\s*$/, '').trim());
  return { name, aside: paren ? paren[2] : '' };
};

const attachAside = (option, aside) => {
  const folded = fold(aside);
  const afterColon = aside.includes(':')
    ? aside.slice(aside.indexOf(':') + 1)
    : aside;
  if (folded.startsWith('INCLUI')) {
    option.detail = describeIncludes(afterColon);
  } else if (/RESPONSABILIZA|POR CONTA/.test(folded) && aside.includes(':')) {
    option.detail = describeDuties(afterColon);
  } else {
    const detail = sentenceCase(aside.trim());
    option.detail = detail.charAt(0).toUpperCase() + detail.slice(1);
  }
};

// --- Leitura principal -------------------------------------------------------

export const parseQuoteText = signedInput => {
  const input = splitFinanceSignature(signedInput).body;
  const data = {
    updated: false,
    client: '',
    route: [],
    collection: '',
    delivery: '',
    modality: '',
    options: [],
    installments: null,
    services: [],
    items: [],
    notes: [],
    unread: [],
  };
  const origins = [];
  const stops = [];
  const destinations = [];
  const routeLines = [];
  const services = [];
  let section = null;
  let option = null;

  const newOption = (name, number = null) => {
    option = { number, name, detail: '', value: null };
    data.options.push(option);
    return option;
  };

  const setValue = value => {
    if (value === null) return;
    if (!option || option.value !== null) newOption('Transporte');
    option.value = value;
  };

  const addRoutePoint = (kind, key, value) => {
    const number = Number(key.match(/(\d+)$/)?.[1]) || null;
    const target = { origin: origins, stop: stops, destination: destinations }[
      kind
    ];
    const values = kind === 'stop' ? splitList(value) : [value];
    values.forEach((place, index) =>
      target.push({
        kind,
        number: number && values.length === 1 ? number : null,
        value: place,
        order: index,
      })
    );
  };

  String(input ?? '')
    .split(/\r?\n/)
    .forEach(rawLine => {
      const line = cleanLine(rawLine);
      if (!line || SEPARATOR.test(line)) return;
      const folded = fold(line);
      const heading = SECTIONS[folded.replace(/:$/, '')];
      if (heading) {
        section = heading;
        return;
      }
      if (/^ORCAMENTO\b/.test(folded) && !line.includes(':')) {
        data.updated = data.updated || folded.includes('ATUALIZADO');
        return;
      }

      const optionHead = line.match(
        /^op[çc][ãa]o\s*(\d+)\s*(?:[:\-–—.]\s*)?(.*)$/i
      );
      if (optionHead) {
        const { name, aside } = splitOptionName(
          optionHead[2].replace(/R\$\s*[\d.,]+/, '').trim()
        );
        newOption(name || 'Transporte', Number(optionHead[1]));
        if (aside) attachAside(option, aside);
        setValue(parseMoney(optionHead[2]));
        section = 'investment';
        return;
      }
      if (/^OPCAO UNICA\b/.test(folded)) {
        newOption('Transporte');
        section = 'investment';
        return;
      }
      if (
        section === 'investment' &&
        /^(SOMENTE )?TRANSPORTE( \+ SERVICOS)?$/.test(folded)
      ) {
        newOption(sentenceCase(line));
        return;
      }

      const paren = line.match(/^\((.+)\)$/);
      if (paren && option && section === 'investment') {
        attachAside(option, paren[1]);
        return;
      }

      if (
        /PARCEL|\d+\s*X\s*(NO CARTAO|SEM JUROS|COM JUROS)|EM ATE \d+\s*X\b/.test(
          folded
        )
      ) {
        const count = parseInstallments(line);
        if (count) data.installments = { count };
        if (line.length > 80 || folded.includes('PIX')) {
          data.notes.push({
            key: 'PAGAMENTO',
            label: 'Pagamento',
            value: line,
          });
        }
        return;
      }

      const kv = line
        .replace(/^[•●▪◦·\-–>]+\s*/, '')
        .match(/^([^:]{1,48}?)\s*:\s*(.*)$/);
      const key = kv ? fold(kv[1]) : '';
      const value = kv ? kv[2].trim() : '';
      const kind = kv ? keyKind(key) : null;

      if (section === 'services' && !kind) {
        const service = looseService(line, rawLine);
        if (service) services.push(service);
        else data.unread.push(line);
        return;
      }

      if (section === 'inventory' && !(kind && kind !== 'service')) {
        if (/^TOTAL\b/.test(folded)) return;
        const item = parseItem(line);
        if (item) data.items.push(item);
        return;
      }

      if (kind === 'client' && value) {
        data.client = isShouting(value) ? titleCase(value) : value;
      } else if (['origin', 'destination', 'stop'].includes(kind) && value) {
        addRoutePoint(kind, key, value);
      } else if (kind === 'routeLine' && value) {
        routeLines.push(value);
      } else if (kind === 'collection' && value) {
        data.collection = value;
      } else if (kind === 'delivery' && value) {
        data.delivery = value;
      } else if (kind === 'modality' && value) {
        data.modality = value;
      } else if (kind === 'transportValue') {
        if (!option || option.value !== null) newOption('Transporte');
        setValue(parseMoney(value));
      } else if (kind === 'value') {
        setValue(parseMoney(value));
      } else if (kind === 'service') {
        services.push(parseService(key, value, rawLine, kv[1]));
      } else if (kind === 'note' && value) {
        data.notes.push({
          key,
          label: sentenceCase(kv[1].trim()),
          value: value.replace(/\.\s*$/, ''),
        });
      } else if (kind === 'company' || kind === 'ignore') {
        // Dados da Rotta vêm de quoteCompany.js; métricas internas não vão ao PDF.
      } else if (section === 'investment' && parseMoney(line) !== null) {
        setValue(parseMoney(line));
      } else if (section === 'company') {
        // Linhas soltas de contato da empresa (ex.: "@rotta.brasil.express").
      } else if (
        /VALIDADE|CONTRATO|DISPONIBILIDADE|RESPONSABILIDADE/.test(folded)
      ) {
        data.notes.push({ key: '', label: '', value: line.replace(/\.$/, '') });
      } else {
        data.unread.push(line);
      }
    });

  if (!origins.length && !destinations.length && routeLines.length) {
    const points = routeLines[0].split(ROUTE_ARROW).filter(Boolean);
    if (points.length >= 2) {
      origins.push({ kind: 'origin', number: null, value: points[0] });
      points
        .slice(1, -1)
        .forEach(point =>
          stops.push({ kind: 'stop', number: null, value: point })
        );
      destinations.push({
        kind: 'destination',
        number: null,
        value: points[points.length - 1],
      });
    }
  }

  data.route = [
    ...labelRoute(origins, 'Origem'),
    ...labelRoute(stops, 'Parada'),
    ...labelRoute(destinations, 'Destino'),
  ].map(({ kind, label, value }) => ({ kind, label, value }));
  data.services = mergeServices(services);
  data.options = data.options.filter(
    entry => entry.value !== null || entry.detail
  );
  return data;
};

// O que falta para o PDF sair completo. "blocking" impede gerar o arquivo.
export const quoteIssues = data => {
  const issues = [];
  if (!data.client) issues.push({ field: 'client', blocking: true });
  if (
    !data.route.some(point => point.kind === 'origin') ||
    !data.route.some(point => point.kind === 'destination')
  ) {
    issues.push({ field: 'route', blocking: true });
  }
  if (!data.options.some(entry => entry.value !== null)) {
    issues.push({ field: 'value', blocking: true });
  }
  if (!data.items.length) issues.push({ field: 'items', blocking: false });
  return issues;
};
