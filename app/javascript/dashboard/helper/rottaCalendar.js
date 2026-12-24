import { isValidPickupDate } from './rottaPickup';
import { shortPlace } from './rottaRoute';

// Days are always "2026-12-27" texts: they sort, compare and never slip with
// the time zone.
export const WEEKDAYS = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];
const WEEKDAY_NAMES = [
  'Domingo',
  'Segunda-feira',
  'Terça-feira',
  'Quarta-feira',
  'Quinta-feira',
  'Sexta-feira',
  'Sábado',
];
const MONTHS = [
  'Janeiro',
  'Fevereiro',
  'Março',
  'Abril',
  'Maio',
  'Junho',
  'Julho',
  'Agosto',
  'Setembro',
  'Outubro',
  'Novembro',
  'Dezembro',
];
const DAY_MS = 86400000;
const utc = day => Date.parse(`${day}T00:00:00Z`);
const iso = time => new Date(time).toISOString().slice(0, 10);

export const addDays = (day, amount) => iso(utc(day) + amount * DAY_MS);
export const diffDays = (from, to) =>
  Math.round((utc(to) - utc(from)) / DAY_MS);
export const weekday = day => new Date(utc(day)).getUTCDay();
export const monthOf = day => day.slice(0, 7);
export const shiftMonth = (month, amount) => {
  const [year, index] = month.split('-').map(Number);
  return iso(Date.UTC(year, index - 1 + amount, 1)).slice(0, 7);
};
export const lastDay = month => addDays(`${shiftMonth(month, 1)}-01`, -1);

// A move leaves the calendar two months after its delivery (RottaPickup.over).
export const MONTHS_KEPT = 2;
export const oldestKept = today => {
  const month = shiftMonth(monthOf(today), -MONTHS_KEPT);
  const day = `${month}-${today.slice(8)}`;
  return day > lastDay(month) ? lastDay(month) : day;
};

// Only the weeks the month needs, starting on Sunday like the calendars here.
export const monthWeeks = month => {
  const first = `${month}-01`;
  const start = addDays(first, -weekday(first));
  const count = Math.ceil((diffDays(start, lastDay(month)) + 1) / 7);
  return Array.from({ length: count }, (_, week) =>
    Array.from({ length: 7 }, (__, day) => addDays(start, week * 7 + day))
  );
};

export const monthTitle = month => {
  const [year, index] = month.split('-');
  return { name: MONTHS[index - 1], year };
};
export const weekdayName = day => WEEKDAY_NAMES[weekday(day)];
export const dayNumber = day => Number(day.slice(8));
// "27 de dezembro", with the year when it is not this one.
export const longDay = (day, today) => {
  const { name, year } = monthTitle(monthOf(day));
  const text = `${dayNumber(day)} de ${name.toLowerCase()}`;
  return today && year !== today.slice(0, 4) ? `${text} de ${year}` : text;
};
// "sáb, 27/12".
export const shortDay = (day, today) => {
  const [year, month, date] = day.split('-');
  const text = `${WEEKDAYS[weekday(day)].toLowerCase()}, ${date}/${month}`;
  return today && year !== today.slice(0, 4)
    ? `${text}/${year.slice(2)}`
    : text;
};
export const relativeDay = (day, today) => {
  const days = diffDays(today, day);
  if (days === 0) return 'hoje';
  if (days === 1) return 'amanhã';
  if (days === -1) return 'ontem';
  return days > 0 ? `em ${days} dias` : `há ${-days} dias`;
};
export const plural = (count, one, many) =>
  `${count} ${count === 1 ? one : many}`;

export const KINDS = {
  pickup: {
    name: 'Coleta',
    many: 'Coletas',
    icon: 'i-lucide-truck',
    place: 'origin',
    done: 'Coletado',
  },
  delivery: {
    name: 'Entrega',
    many: 'Entregas',
    icon: 'i-lucide-package-check',
    place: 'destination',
    done: 'Entregue',
  },
};
const ORDER = { pickup: 0, delivery: 1 };

export const pickupEnd = move => move.ends_on || move.starts_on;
// It already happened: somebody said so or the client is in Finalizados. The
// server decides both this and `over` (Rotta::Calendar::Outcome).
export const isDone = (move, kind) => Boolean(move.done?.[kind]);
const lastDayOf = (move, kind) =>
  kind === 'pickup' ? pickupEnd(move) : move.delivery_on;
// The day is over and nobody said whether it happened.
export const isUnconfirmed = (move, kind, today) => {
  const day = lastDayOf(move, kind);
  return (
    move.stage === 'closed' &&
    Boolean(day) &&
    day < today &&
    !isDone(move, kind)
  );
};
// "Já foi feita?": of the two, only the last one that is late is asked.
export const unconfirmedKind = (move, today) =>
  ['delivery', 'pickup'].find(kind => isUnconfirmed(move, kind, today)) || '';
// Nothing left to do in this move: only then it gets crossed out. Collected and
// still on the road is another thing.
export const isOver = move => Boolean(move.over);

// What a move puts on the calendar: its pickup, one day or a window, and its
// delivery.
export const eventsOf = move => {
  const events = [];
  if (isValidPickupDate(move.starts_on))
    events.push({
      kind: 'pickup',
      first: move.starts_on,
      last: pickupEnd(move),
    });
  if (isValidPickupDate(move.delivery_on))
    events.push({
      kind: 'delivery',
      first: move.delivery_on,
      last: move.delivery_on,
    });
  return events.map(event => ({
    ...event,
    key: `${move.id}-${event.kind}`,
    id: move.id,
    done: isDone(move, event.kind),
    over: isOver(move),
    move,
  }));
};

// What still has to happen comes first.
const byKind = (a, b) =>
  Number(a.done) - Number(b.done) ||
  ORDER[a.kind] - ORDER[b.kind] ||
  a.move.name.localeCompare(b.move.name, 'pt-BR');

export const eventsOn = (events, day) =>
  events.filter(({ first, last }) => first <= day && last >= day).sort(byKind);

export const onTheRoad = (moves, day) =>
  moves
    .filter(move => pickupEnd(move) < day && move.delivery_on > day)
    .sort((a, b) => a.delivery_on.localeCompare(b.delivery_on));

// The events of a week, each one on the first free line, so a pickup window
// is one continuous bar.
export const weekLines = (events, week) => {
  const [start, end] = [week[0], week[6]];
  const segments = events
    .filter(({ first, last }) => first <= end && last >= start)
    .map(event => ({
      ...event,
      from: event.first < start ? 0 : diffDays(start, event.first),
      to: event.last > end ? 6 : diffDays(start, event.last),
      opensBefore: event.first < start,
      goesOn: event.last > end,
    }))
    .sort(
      (a, b) =>
        Number(a.done) - Number(b.done) ||
        b.to - b.from - (a.to - a.from) ||
        byKind(a, b)
    );
  const lines = [];
  segments.forEach(segment => {
    let line = lines.findIndex(taken =>
      taken.every(other => segment.from > other.to || segment.to < other.from)
    );
    if (line < 0) line = lines.push([]) - 1;
    lines[line].push(segment);
    segment.line = line;
  });
  return { segments, lines: lines.length };
};

// What fits in the height of the week; the rest becomes "+2 mais".
export const fitWeek = ({ segments, lines }, room) => {
  if (lines <= room) return { shown: segments, hidden: Array(7).fill(0) };
  const limit = Math.max(room - 1, 0);
  return {
    shown: segments.filter(({ line }) => line < limit),
    hidden: Array.from(
      { length: 7 },
      (_, day) =>
        segments.filter(
          ({ line, from, to }) => line >= limit && from <= day && to >= day
        ).length
    ),
  };
};

// Who the team has to hire for a place: the helpers, and who takes the furniture
// apart at the pickup and puts it together at the delivery.
export const ROLES = {
  helper: { field: 'helpers', icon: 'i-lucide-users-round' },
  fitter: { field: 'fitters', icon: 'i-lucide-wrench' },
};
const KIND_OF = { origin: 'pickup', destination: 'delivery' };
// 'hired', 'pending', 'past' (nobody marked and the day is over), 'none' or
// 'unknown' (the profile does not say).
export const crewState = (move, place, today, role = 'helper') => {
  const status = move[ROLES[role].field]?.[place]?.status || 'none';
  if (status !== 'pending') return status;
  const kind = KIND_OF[place];
  const day = lastDayOf(move, kind);
  return isDone(move, kind) || (day && day < today) ? 'past' : 'pending';
};
// What a pickup or a delivery needs, one entry for each role that it has.
export const crewOf = (event, today) => {
  const { place } = KINDS[event.kind];
  return Object.entries(ROLES)
    .map(([role, { field, icon }]) => ({
      ...event.move[field]?.[place],
      role,
      icon,
      place,
      state: crewState(event.move, place, today, role),
    }))
    .filter(({ state }) => ['pending', 'hired', 'past'].includes(state));
};
export const pendingCrew = (event, today) =>
  crewOf(event, today).filter(({ state }) => state === 'pending');
export const helpersText = count => plural(count, 'ajudante', 'ajudantes');
export const FITTING = { origin: 'desmontar', destination: 'montar' };
// "2 ajudantes", "montador para desmontar 3 móveis".
export const crewText = ({ role, count, items = [], place }) =>
  role === 'fitter'
    ? `montador para ${FITTING[place]} ${plural(items.length, 'móvel', 'móveis')}`
    : helpersText(count);

export const missingDelivery = move =>
  move.stage === 'closed' && !move.delivery_on;

// Everything of a move that waits for a person, the most urgent first.
export const needsOf = (move, today) => {
  const needs = move.requests.map(request => ({
    type: 'request',
    key: `${move.id}-request-${request.kind}`,
    day: request.date,
    request,
    move,
  }));
  ['pickup', 'delivery'].forEach(kind => {
    const day = kind === 'pickup' ? move.starts_on : move.delivery_on;
    // "A entrega já foi feita?", unless the conversation already asked it.
    if (
      unconfirmedKind(move, today) === kind &&
      !move.requests.some(request => request.kind === kind)
    )
      needs.push({
        type: 'confirm',
        key: `${move.id}-confirm-${kind}`,
        day,
        kind,
        move,
      });
    pendingCrew({ move, kind }, today).forEach(crew =>
      needs.push({
        ...crew,
        type: 'crew',
        key: `${move.id}-${crew.role}-${crew.place}`,
        day: day && day < today ? today : day || '9999',
        kind,
        move,
      })
    );
  });
  if (missingDelivery(move))
    needs.push({
      type: 'delivery',
      key: `${move.id}-delivery`,
      day: move.starts_on,
      move,
    });
  return needs;
};

const NEED_ORDER = { request: 0, confirm: 1, crew: 2, delivery: 3 };
export const allNeeds = (moves, today) =>
  moves
    .flatMap(move => needsOf(move, today))
    .sort(
      (a, b) =>
        (a.type === 'request' ? 0 : 1) - (b.type === 'request' ? 0 : 1) ||
        a.day.localeCompare(b.day) ||
        NEED_ORDER[a.type] - NEED_ORDER[b.type]
    );

// The numbers are what is left to do; what is over has its own.
export const FILTERS = {
  pickup: event => event.kind === 'pickup' && !event.done,
  delivery: event => event.kind === 'delivery' && !event.done,
  crew: (event, today) => pendingCrew(event, today).length > 0,
  dates: (event, today) =>
    event.move.requests.some(({ kind }) => kind === event.kind) ||
    unconfirmedKind(event.move, today) === event.kind ||
    (event.kind === 'pickup' && missingDelivery(event.move)),
  done: event => event.over,
};
export const countsFor = (events, first, last, today) => {
  const inside = events.filter(
    event => event.first <= last && event.last >= first
  );
  return Object.fromEntries(
    Object.entries(FILTERS).map(([key, matches]) => [
      key,
      inside.filter(event => matches(event, today)).length,
    ])
  );
};

// Where the trip is today, in one line.
export const tripStatus = (move, today) => {
  const { starts_on: start, delivery_on: delivery } = move;
  if (isOver(move)) {
    const when =
      delivery === today ? 'hoje' : delivery && shortDay(delivery, today);
    return { key: 'done', text: when ? `Entregue ${when}` : 'Concluída' };
  }
  if (today < start)
    return { key: 'waiting', text: `Coleta ${relativeDay(start, today)}` };
  if (today <= pickupEnd(move) && !isDone(move, 'pickup'))
    return {
      key: 'pickup',
      text: move.ends_on ? 'Na janela de coleta' : 'Coleta hoje',
    };
  const loaded = isDone(move, 'pickup');
  if (!delivery)
    return {
      key: 'open',
      text: loaded ? 'Coletado, sem data de entrega' : 'Sem data de entrega',
    };
  if (today < delivery)
    return {
      key: 'road',
      text: `${loaded ? 'Coletado' : 'Na estrada'}, chega ${relativeDay(delivery, today)}`,
    };
  if (today === delivery) return { key: 'delivery', text: 'Entrega hoje' };
  return { key: 'late', text: `Entrega era ${shortDay(delivery, today)}` };
};
// 0 before the pickup, 1 from the delivery on.
export const tripProgress = (move, today) => {
  if (!move.delivery_on || today <= move.starts_on) return 0;
  const total = diffDays(move.starts_on, move.delivery_on);
  return total > 0
    ? Math.min(diffDays(move.starts_on, today) / total, 1)
    : Number(today >= move.delivery_on);
};

// The bars of a trip inside a period: pickup, road and delivery, as columns.
export const tripBars = (move, first, last) => {
  const loaded = pickupEnd(move);
  const { starts_on: start, delivery_on: delivery } = move;
  const sameDay = delivery && delivery <= loaded;
  const parts = [
    { kind: sameDay ? 'both' : 'pickup', first: start, last: loaded },
  ];
  if (missingDelivery(move))
    parts.push({
      kind: 'open',
      first: addDays(loaded, 1),
      last: addDays(loaded, 4),
    });
  else if (delivery && !sameDay) {
    if (diffDays(loaded, delivery) > 1)
      parts.push({
        kind: 'road',
        first: addDays(loaded, 1),
        last: addDays(delivery, -1),
      });
    parts.push({ kind: 'delivery', first: delivery, last: delivery });
  }
  return parts
    .filter(part => part.first <= last && part.last >= first)
    .map(part => ({
      ...part,
      from: part.first < first ? 0 : diffDays(first, part.first),
      to: diffDays(first, part.last > last ? last : part.last),
      days: diffDays(part.first, part.last) + 1,
    }));
};

const plain = value =>
  String(value || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase();
const wordCount = value => (plain(value).match(/[a-z0-9]+/g) || []).length;
const WITH_STATE = / - [A-Z]{2}$/;

// The profile may hold a city or a whole address. The screen always shows
// "Cidade - UF"; the rest of the text stays for the details and the map.
const tidyPlace = (text, address) => {
  const place = shortPlace(text);
  const other = WITH_STATE.test(place) ? '' : shortPlace(address);
  const extra = wordCount(text) > wordCount(place) ? text : '';
  return {
    place: WITH_STATE.test(other) ? other : place,
    address: address || extra,
    full: address || text,
  };
};
export const tidyMove = move => {
  const from = tidyPlace(move.origin, move.origin_address);
  const to = tidyPlace(move.destination, move.destination_address);
  return {
    ...move,
    origin: from.place,
    origin_address: from.address,
    origin_full: from.full,
    destination: to.place,
    destination_address: to.address,
    destination_full: to.full,
  };
};

// Name, city or phone; the ones still to happen come first.
export const searchMoves = (moves, query, today) => {
  const words = plain(query).split(/\s+/).filter(Boolean);
  if (!words.length) return [];
  return moves
    .filter(move => {
      const text = plain(
        [
          move.name,
          move.phone,
          move.origin,
          move.destination,
          move.origin_full,
          move.destination_full,
        ].join(' ')
      );
      return words.every(word => text.includes(word));
    })
    .sort((a, b) => {
      const late = move =>
        (move.delivery_on || move.starts_on) < today ? 1 : 0;
      return late(a) - late(b) || a.starts_on.localeCompare(b.starts_on);
    });
};

// Where the AI got a day from, for people to judge it at a glance.
export const evidence = ({ audio, said_by: author }) => {
  if (!author) return audio ? 'A IA ouviu num áudio' : 'A IA leu na conversa';
  const who = author === 'cliente' ? 'o cliente' : author;
  if (!audio) return `A IA leu o que ${who} escreveu`;
  return `A IA ouviu ${who === author ? `${who} dizer` : 'o cliente dizer'} num áudio`;
};

const DONE_BY = {
  label: 'Cliente com a etiqueta Finalizados',
  delivered: 'A entrega já foi feita',
};
// How the calendar knows that it happened: { text, quote }.
export const doneReason = (move, kind) => {
  const proof = move.proof?.[kind];
  if (proof?.quote) return { text: evidence(proof), quote: proof.quote };
  if (proof?.by) return { text: `Marcado por ${proof.by}` };
  return { text: DONE_BY[move.done_by?.[kind]] || '' };
};

// One change of the history: the pickup and the delivery that moved together.
export const groupLog = log => {
  const groups = [];
  log.forEach(entry => {
    const last = groups[groups.length - 1];
    if (last && last.at === entry.at && last.source === entry.source)
      last.entries.push(entry);
    else
      groups.push({
        id: entry.id,
        at: entry.at,
        source: entry.source,
        by: entry.by,
        quote: entry.quote,
        audio: entry.audio,
        said_by: entry.said_by,
        entries: [entry],
      });
  });
  return groups;
};
// Still the date in force, so it can go back.
export const canUndo = (move, group) =>
  ['person', 'ai'].includes(group.source) &&
  group.entries.every(
    entry =>
      !entry.undone &&
      !entry.undo_of &&
      (entry.kind === 'delivery'
        ? move.delivery_source === 'chat' && move.delivery_on === entry.to
        : move.starts_on === entry.to &&
          (move.ends_on || null) === (entry.to_end || null))
  );

export const dateRange = (first, last, today) => {
  if (!first) return 'sem data';
  if (!last || last === first) return shortDay(first, today);
  return `${shortDay(first, today)} a ${shortDay(last, today)}`;
};

// What the calendar was showing: the server refuses to write over somebody
// else's change. A delivery that came from the contract is still blank there.
export const shownDates = move => ({
  starts_on: move.starts_on || '',
  ends_on: move.ends_on || '',
  delivery_on: move.delivery_source === 'chat' ? move.delivery_on : '',
});

// The dates after dragging an event to another day. A pickup window keeps its
// length, and a delivery that would stay behind goes along.
export const movedDates = (move, kind, day) => {
  const delivery = move.delivery_on || '';
  if (kind === 'delivery') return { ...shownDates(move), delivery_on: day };
  const shift = diffDays(move.starts_on, day);
  const end = move.ends_on ? addDays(move.ends_on, shift) : '';
  const behind = delivery && delivery < (end || day);
  return {
    starts_on: day,
    ends_on: end,
    delivery_on: behind ? addDays(delivery, shift) : delivery,
  };
};
