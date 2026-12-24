// Dates of a freight in the words of the pass. "2026-12-22" is a day, not an
// instant: everything here compares calendar days, never time zones.
const DAY = 86_400_000;

const dayNumber = value => {
  const match = /^(\d{4})-(\d{2})-(\d{2})/.exec(value || '');
  return match
    ? Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3])) / DAY
    : null;
};

const todayNumber = now =>
  Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()) / DAY;

export const daysBetween = (from, to) => {
  const start = dayNumber(from);
  const end = dayNumber(to);
  return start === null || end === null ? null : end - start;
};

// "ter, 22 de dez"
export const longDay = value => {
  const day = dayNumber(value);
  if (day === null) return '';
  return new Date(day * DAY)
    .toLocaleDateString('pt-BR', {
      weekday: 'short',
      day: 'numeric',
      month: 'short',
      timeZone: 'UTC',
    })
    .replace(/\./g, '');
};

const countdown = (what, days) => {
  if (days === 0) return { text: `${what} hoje`, tone: 'now' };
  if (days === 1) return { text: `${what} amanhã`, tone: 'soon' };
  return { text: `${what} em ${days} dias`, tone: 'later' };
};

// What comes next for this freight, by the agreed dates. done: what the
// calendar already knows that happened.
export const freightMoment = (freight, now = new Date(), done = {}) => {
  if (done.delivery) return { text: 'Entregue', tone: 'done' };
  if (freight?.status === 'finished')
    return { text: 'Concluído', tone: 'done' };
  const today = todayNumber(now);
  const pickup = dayNumber(freight?.collection_date);
  if (pickup !== null && pickup >= today && !done.pickup)
    return countdown('Coleta', pickup - today);
  const delivery = dayNumber(freight?.delivery_date);
  if (delivery !== null && delivery >= today)
    return countdown('Entrega', delivery - today);
  return null;
};
