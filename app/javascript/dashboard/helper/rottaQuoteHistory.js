// The quotes of a client as a timeline: what the calculator sent, in the words
// the team uses. Amounts and changes come ready from it; nothing is worked out
// here that it did not write, so the screen never shows a change nobody made.

const fold = text =>
  String(text || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, ' ')
    .trim();

export const parseBRL = value => {
  if (typeof value === 'number') return Number.isFinite(value) ? value : null;
  const [digits] = String(value || '').match(/\d[\d.,]*/) || [];
  if (!digits) return null;
  // "7.700" is seven thousand; "7700.50" came from a system.
  const plain = /,\d{1,2}\.?$/.test(digits)
    ? digits.replace(/\./g, '').replace(',', '.')
    : digits.replace(/[.,](?=\d{3}(\D|$))/g, '');
  const number = Number.parseFloat(plain);
  return Number.isFinite(number) && number > 0 ? number : null;
};

export const formatBRL = value =>
  new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' })
    .format(value)
    .replace(/\u00a0/g, ' ');

const cents = value => Math.round((value || 0) * 100);
export const sameAmount = (left, right) =>
  Boolean(left) && Boolean(right) && cents(left) === cents(right);

const holds = (whole, part) => {
  const words = whole.split(' ');
  return part.split(' ').every(word => words.includes(word));
};

// "Barbacena/MG e Rio de Janeiro/RJ" has two stops: leaving one is a change.
const stops = text =>
  (String(text || '').match(/[/(,–-]\s*[A-Z]{2}(?![\p{L}])/gu) || []).length;

// Writing the same place in another way, or without the street, is not a
// change; the full street of the same city is only the address that was missing.
const placeChange = (name, from, to) => {
  const [before, after] = [fold(from), fold(to)];
  if (!after || before === after) return null;
  if (before && holds(before, after) && stops(from) < 2) return null;
  const completed = before && holds(after, before);
  const origin = name === 'Origem';
  const place = origin ? 'coleta' : 'entrega';
  return {
    type: origin ? 'pickup' : 'delivery',
    text: completed
      ? `Endereço da ${place} completado: ${to}`
      : `${origin ? 'Coleta' : 'Entrega'} mudou de ${from || 'a definir'} para ${to}`,
  };
};

// "➕ Incluiu: 2 Camas", "🔄 Caixas: 10 → 18", "🗓️ Coleta: 05/01 → A combinar"…
export const parseChange = line => {
  const text = String(line || '')
    .replace(/^[^\p{L}\p{N}]+/u, '')
    .replace(/\s+/g, ' ')
    .trim();
  if (!text) return null;
  const [, name, rest] = text.match(/^([^:]+):\s*(.*)$/) || [null, text, ''];
  if (name === 'Incluiu') return rest ? { type: 'in', text: rest } : null;
  if (name === 'Retirou') return rest ? { type: 'out', text: rest } : null;

  const [, from, to] = rest.match(/^(.*?)\s*→\s*(.*)$/) || [];
  if (name === 'Origem' || name === 'Destino')
    return placeChange(name, from, to);
  if (name === 'Coleta' && to !== undefined)
    return {
      type: 'date',
      text: `Dia da coleta: de ${from || 'a combinar'} para ${to}`,
    };
  if (/^(Desmontar|Montar) /.test(name)) {
    const left = /^saiu\s+/i.test(rest);
    const what = rest.replace(/^(saiu|\+)\s*/i, '');
    const service = name.startsWith('Des') ? 'desmontagem' : 'montagem';
    return {
      type: left ? 'service-out' : 'service-in',
      text: `${left ? 'Sem' : 'Com'} ${service}: ${what}`,
    };
  }
  if (to !== undefined)
    return { type: 'amount', text: `${name}: de ${from} para ${to}` };
  return { type: 'other', text };
};

const GROUPS = [
  { type: 'in', label: 'Entrou', icon: 'i-lucide-plus', tone: 'in' },
  { type: 'out', label: 'Saiu', icon: 'i-lucide-minus', tone: 'out' },
];
const ICONS = {
  amount: 'i-lucide-arrow-up-down',
  date: 'i-lucide-calendar-days',
  pickup: 'i-lucide-map-pin',
  delivery: 'i-lucide-map-pin',
  'service-in': 'i-lucide-wrench',
  'service-out': 'i-lucide-wrench',
  other: 'i-lucide-pencil',
};

// "Caixas/Sacos grandes" is the calculator's name for any box: the same
// quantity coming back as "25 Caixas (roupas)" is the same boxes.
const GENERIC_BOXES = /^(\d+ )?caixas\/sacos grandes$/i;
const withoutRenamedBoxes = parsed => {
  const generic = parsed.find(
    item => item.type === 'out' && GENERIC_BOXES.test(item.text)
  );
  if (!generic) return parsed;
  const quantity = generic.text.match(/^\d+/)?.[0] || '1';
  const renamed = parsed.find(
    item =>
      item.type === 'in' &&
      new RegExp(`^${quantity} (caixas?|sacos?)\\b(?! de som)`, 'i').test(
        item.text
      )
  );
  return renamed
    ? parsed.filter(item => item !== generic && item !== renamed)
    : parsed;
};

// One line for everything that came in, one for what left, one for each of
// the others.
export const changeLines = changes => {
  const parsed = withoutRenamedBoxes(
    (changes || []).map(parseChange).filter(Boolean)
  );
  // "Montagem: 0 → 1" says less than the furniture already named beside it.
  const named = service =>
    parsed.some(
      item =>
        item.type.startsWith('service') && item.text.includes(` ${service}:`)
    );
  const useful = parsed.filter(
    ({ type, text }) =>
      type !== 'amount' ||
      !(
        (text.startsWith('Montagem:') && named('montagem')) ||
        (text.startsWith('Desmontagem:') && named('desmontagem'))
      )
  );
  const grouped = GROUPS.map(({ type, ...group }) => ({
    ...group,
    items: useful.filter(item => item.type === type).map(item => item.text),
  })).filter(group => group.items.length);
  const others = useful
    .filter(item => !GROUPS.some(group => group.type === item.type))
    .map(({ type, text }) => ({
      icon: ICONS[type],
      tone: type,
      items: [text],
    }));
  return [...grouped, ...others];
};

const moved = difference => {
  if (difference === 0) return { tone: 'same', text: 'Mesmo valor' };
  return difference > 0
    ? { tone: 'up', text: `Subiu ${formatBRL(difference)}` }
    : { tone: 'down', text: `Baixou ${formatBRL(-difference)}` };
};

const pricesOf = quote => {
  const total = parseBRL(quote.value);
  const alone = parseBRL(quote.transport_only) || total;
  return { total, alone, two: !sameAmount(alone, total) };
};

// Taking the helpers out lowers the total and can still raise the transport:
// the total alone would hide it.
const outcomeOf = (now, before) => {
  const gap = (left, right) => (cents(left) - cents(right)) / 100;
  const total = gap(now.total, before.total);
  const alone = gap(now.alone, before.alone);
  const note =
    now.two !== before.two && total !== alone
      ? `Só o transporte: ${moved(alone).text.toLowerCase().replace('r$', 'R$')}`
      : '';
  return { ...moved(total), note };
};

const titleOf = (quote, isFirst) => {
  if (quote.kind === 'pasted') return 'Enviado à mão';
  if (quote.kind === 'discount') return 'Pedido de desconto';
  if (quote.previous_code) return 'Recálculo';
  return isFirst ? 'Primeiro orçamento' : 'Novo orçamento';
};

const itemsOf = quote =>
  (quote.items || [])
    .filter(item => item?.name)
    .map(item => ({ name: item.name, quantity: Number(item.quantity) || 1 }));

// history: the quotes, newest first, as the server gives them.
export const quoteTimeline = history => {
  const quotes = (history || []).filter(quote => parseBRL(quote?.value));
  const byCode = new Map(quotes.map(quote => [quote.code, quote]));
  return quotes.map((quote, index) => {
    const previous = byCode.get(quote.previous_code);
    const prices = pricesOf(quote);
    const items = itemsOf(quote);
    return {
      code: quote.code,
      at: quote.at,
      pasted: quote.kind === 'pasted',
      title: titleOf(quote, index === quotes.length - 1),
      asked:
        quote.kind === 'discount' && parseBRL(quote.asked)
          ? formatBRL(parseBRL(quote.asked))
          : '',
      // Two quotes that are not linked can be two different moves: comparing
      // their amounts would say something false.
      outcome: previous ? outcomeOf(prices, pricesOf(previous)) : null,
      prices: [
        { value: prices.total, label: prices.two ? 'com os serviços' : '' },
        ...(prices.two
          ? [{ value: prices.alone, label: 'só o transporte' }]
          : []),
      ],
      lines: changeLines(quote.changes),
      cubage: Number(quote.cubage) || 0,
      vehicle: quote.vehicle || '',
      items,
      pieces: items.reduce((total, item) => total + item.quantity, 0),
      services: (quote.services || []).filter(Boolean),
      messageId: quote.message_id || null,
      conversationId: quote.conversation_id || null,
    };
  });
};

// The amount written in the profile and how it relates to what was sent.
export const profileAmount = (typed, timeline) => {
  const value = parseBRL(typed);
  if (!value) return { value: null, known: false };
  const known = timeline.some(entry =>
    entry.prices.some(price => sameAmount(price.value, value))
  );
  return { value, known };
};

// The parcels of a contract are rounded one by one: some cents may be missing.
const nearAmount = (left, right) =>
  Boolean(left) && Boolean(right) && Math.abs(cents(left) - cents(right)) <= 5;

const CHOSEN = {
  contract: 'Valor contratado',
  closed: 'Valor fechado com o cliente',
  profile: 'Valor em uso no perfil',
};

// The amount that counts for this client, wherever its quote is in the
// timeline: the signed contract, else what the team left in the profile.
export const chosenAmount = (timeline, { typed, contract, closed } = {}) => {
  const inProfile = parseBRL(typed);
  const value = contract || inProfile;
  if (!value) return null;
  const isIt = price => nearAmount(price.value, value);
  const entry = timeline.find(({ prices }) => prices.some(isIt));
  const price = entry?.prices.find(isIt);
  const alone = entry?.prices.length > 1 && price === entry.prices[1];
  let kind = 'profile';
  if (contract) kind = 'contract';
  else if (closed) kind = 'closed';
  return {
    kind,
    title: CHOSEN[kind],
    badge: { contract: 'Contratado', closed: 'Fechado', profile: 'No perfil' }[
      kind
    ],
    value,
    code: entry?.code || null,
    price: price?.value || null,
    detail: alone
      ? 'Só o transporte, sem os serviços'
      : price?.label && 'Com os serviços',
    from: entry ? { title: entry.title, at: entry.at } : null,
    // The profile still shows another amount than the one that was signed.
    outdated: contract && !nearAmount(inProfile, contract) ? inProfile : null,
  };
};

export const quoteDay = at => {
  const date = new Date(at || '');
  if (Number.isNaN(date.getTime())) return '';
  const options = { timeZone: 'America/Sao_Paulo' };
  const day = new Intl.DateTimeFormat('pt-BR', {
    ...options,
    day: '2-digit',
    month: '2-digit',
  }).format(date);
  const time = new Intl.DateTimeFormat('pt-BR', {
    ...options,
    hour: '2-digit',
    minute: '2-digit',
  }).format(date);
  return `${day} às ${time}`;
};
