// Text cards the "+" composer menu inserts into the reply. WhatsApp renders
// *bold*, so each card reads like a native shared item in the client's chat.

const clean = value => String(value || '').trim();

export const formatPixCard = ({ key, holder } = {}) => {
  const pixKey = clean(key);
  if (!pixKey) return '';
  const lines = ['*Pagamento via Pix*', `Chave: ${pixKey}`];
  if (clean(holder)) lines.push(`Favorecido: ${clean(holder)}`);
  return lines.join('\n');
};

export const formatContactCard = ({ name, phone } = {}) => {
  if (!clean(name) || !clean(phone)) return '';
  return [`*Contato: ${clean(name)}*`, `Telefone: ${clean(phone)}`].join('\n');
};

const formatEventDate = isoDate => {
  const [year, month, day] = clean(isoDate).split('-');
  if (!year || !month || !day) return clean(isoDate);
  return `${day}/${month}/${year}`;
};

export const formatEventCard = ({ name, date, time, place } = {}) => {
  if (!clean(name) || !clean(date)) return '';
  const when = clean(time)
    ? `${formatEventDate(date)} às ${clean(time)}`
    : formatEventDate(date);
  const lines = [`*${clean(name)}*`, `Data: ${when}`];
  if (clean(place)) lines.push(`Local: ${clean(place)}`);
  return lines.join('\n');
};
