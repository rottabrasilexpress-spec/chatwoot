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
    .replace(/&#39;/g, "'");

export const plainSnippet = (value, max = 140) => {
  const text = stripHtml(value)
    .replace(/[*_~`>#]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  return text.length > max ? `${text.slice(0, max - 1)}…` : text;
};

export const threadSubject = conversation =>
  conversation?.additional_attributes?.mail_subject ||
  conversation?.meta?.sender?.name ||
  '(sem assunto)';

export const threadSender = conversation => {
  const sender = conversation?.meta?.sender || {};
  return {
    name: sender.name || sender.email || 'Sem nome',
    email: sender.email || '',
    id: sender.id,
  };
};

export const threadSnippet = conversation => {
  const last = conversation?.last_non_activity_message;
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
      name: message.sender?.name || sender.name,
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
