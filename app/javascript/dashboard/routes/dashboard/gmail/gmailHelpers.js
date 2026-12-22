// Helpers for the Gmail view (sidebar "Gmail"): the Rotta mailbox is the
// chat's e-mail inbox; every e-mail thread is one conversation.

export const isEmailInbox = inbox =>
  (inbox?.channel_type || inbox?.channelType) === 'Channel::Email';

const stripHtml = html =>
  String(html || '')
    .replace(/<style[\s\S]*?<\/style>/gi, ' ')
    .replace(/<script[\s\S]*?<\/script>/gi, ' ')
    .replace(/<[^>]+>/g, ' ')
    .replace(/&nbsp;/g, ' ')
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&(?:zwnj|zwj|shy|#8199|#847);/g, '');

// Tracking links and CSS that leak into the plain text say nothing.
const dropNoise = text =>
  text
    .replace(/[(<[]?\s*https?:\/\/\S+\s*[)>\]]?/gi, ' ')
    .replace(/[\d\s]*[*.#\w-]*\{[^{}]*\}/g, ' ');

export const plainSnippet = (value, max = 140) => {
  const text = dropNoise(stripHtml(value))
    .replace(/[*_~`>#]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  return text.length > max ? `${text.slice(0, max - 1)}…` : text;
};

export const threadSubject = conversation =>
  conversation?.additional_attributes?.mail_subject?.trim() || '(sem assunto)';

const capital = word => word.charAt(0).toUpperCase() + word.slice(1);
const PUBLIC_MAIL =
  /^(gmail|googlemail|hotmail|outlook|live|msn|yahoo|icloud|me|uol|bol|terra|ig|globo|globomail|proton|protonmail)$/;
const BRANDS = {
  infinitepay: 'InfinitePay',
  facebookmail: 'Facebook',
  metamail: 'Meta',
  task4pros: 'Meu Chapa',
  rottabrasilexpress: 'Rotta Brasil Express',
};

// "ajuda@clicksign.com" -> "Clicksign"; empty for personal mail providers.
const brandOf = email => {
  const parts = String(email || '')
    .toLowerCase()
    .split('@')[1]
    ?.split('.');
  if (!parts || parts.length < 2) return '';
  const country =
    parts.length > 2 &&
    parts[parts.length - 1].length === 2 &&
    /^(com|net|org|gov|edu|co|adv|ind|eng)$/.test(parts[parts.length - 2]);
  const root = parts[parts.length - (country ? 3 : 2)];
  if (PUBLIC_MAIL.test(root)) return '';
  return BRANDS[root] || root.split(/[-_]/).map(capital).join(' ');
};

// Who wrote, as Gmail shows it. The contact of an automatic address was often
// saved with only its first part ("ajuda", "noreply").
export const senderLabel = ({ fromName, name, email } = {}) => {
  if (fromName) return fromName;
  const local = String(email || '')
    .split('@')[0]
    .toLowerCase();
  const known = String(name || '').trim();
  if (known && known.toLowerCase() !== local && !known.includes('@'))
    return known;
  return BRANDS[local] || brandOf(email) || known || email || 'Sem nome';
};

const SMALL_WORDS = new Set(['de', 'da', 'do', 'das', 'dos', 'e']);
const DOC_KINDS = {
  contrato: 'Contrato',
  inventario: 'Inventário',
  os: 'Ordem de serviço',
  ordem: 'Ordem de serviço',
};
// ClickSign sends the same subject for every document: the file inside says
// which one. "inventario-LUIZA_GAVIOLI.pdf" -> "Inventário de Luiza Gavioli".
export const documentIn = value => {
  const file = dropNoise(stripHtml(value)).match(
    /[^\s()<>"'/\\]+\.pdf\b/i
  )?.[0];
  if (!file) return '';
  const [, prefix, rest] =
    file.replace(/\.pdf$/i, '').match(/^([a-z]+)[-_](.+)$/i) || [];
  const kind = DOC_KINDS[prefix?.toLowerCase()];
  if (!kind) return file;
  const person = rest
    .replace(/^de[-_]servico[-_]/i, '')
    .split(/[-_\s]+/)
    .filter(Boolean)
    .map(word => word.toLowerCase())
    .map((word, index) =>
      index && SMALL_WORDS.has(word) ? word : capital(word)
    )
    .join(' ');
  return `${kind} de ${person}`;
};

// The list sends the latest message of each thread in `messages`.
const lastMessage = conversation =>
  conversation?.last_non_activity_message || conversation?.messages?.[0];

export const threadDocument = conversation => {
  const last = lastMessage(conversation);
  return documentIn(
    last?.content_attributes?.email?.text_content?.full || last?.content
  );
};

export const threadSender = conversation => {
  const sender = conversation?.meta?.sender || {};
  const last = lastMessage(conversation);
  return {
    name: senderLabel({
      fromName:
        last?.message_type === 0 && last.content_attributes?.email?.from_name,
      name: sender.name,
      email: sender.email,
    }),
    email: sender.email || '',
    id: sender.id,
  };
};

export const threadSnippet = conversation => {
  const last = lastMessage(conversation);
  if (!last) return '';
  const email = last.content_attributes?.email;
  const body =
    email?.text_content?.reply ||
    email?.text_content?.full ||
    email?.html_content?.reply ||
    last.content;
  return plainSnippet(body);
};

// Gmail style: time today, "16 de dez." this year, "16/12/2025" before.
export const gmailDate = (unix, now = new Date()) => {
  if (!unix) return '';
  const date = new Date(Number(unix) * 1000);
  const sameDay = date.toDateString() === now.toDateString();
  if (sameDay)
    return date.toLocaleTimeString('pt-BR', {
      hour: '2-digit',
      minute: '2-digit',
    });
  if (date.getFullYear() === now.getFullYear())
    return date
      .toLocaleDateString('pt-BR', { day: 'numeric', month: 'short' })
      .replace(' de ', ' de ');
  return date.toLocaleDateString('pt-BR');
};

export const fullDate = unix =>
  unix
    ? new Date(Number(unix) * 1000).toLocaleString('pt-BR', {
        weekday: 'short',
        day: 'numeric',
        month: 'short',
        year: 'numeric',
        hour: '2-digit',
        minute: '2-digit',
      })
    : '';

export const initialsOf = name =>
  String(name || '?')
    .trim()
    .split(/\s+/)
    .slice(0, 2)
    .map(part => part[0])
    .join('')
    .toUpperCase() || '?';

// The visible messages of a thread: no activity lines, no private notes.
export const threadMessages = messages =>
  (messages || [])
    .filter(message => message.message_type !== 2 && !message.private)
    .sort((a, b) => a.created_at - b.created_at);

export const messageBody = message => {
  const email = message?.content_attributes?.email || {};
  return {
    html: email.html_content?.full || '',
    text: email.text_content?.full || message?.content || '',
  };
};

export const messageFrom = (message, conversation) => {
  const email = message?.content_attributes?.email;
  if (message?.message_type === 0) {
    const sender = threadSender(conversation);
    return {
      name: senderLabel({
        fromName: email?.from_name,
        name: message.sender?.name || sender.name,
        email: (email?.from || [])[0] || sender.email,
      }),
      email: (email?.from || [])[0] || message.sender?.email || sender.email,
    };
  }
  return {
    name: message?.sender?.name || 'Rotta Brasil Express',
    email: '',
  };
};

export const replySubject = (subject, prefix) => {
  const clean = String(subject || '').replace(
    /^\s*((re|fwd?|enc|res)\s*:\s*)+/i,
    ''
  );
  return `${prefix}: ${clean}`.trim();
};

export const splitEmails = value =>
  String(value || '')
    .split(/[,;\s]+/)
    .map(item => item.trim())
    .filter(item => /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(item));
