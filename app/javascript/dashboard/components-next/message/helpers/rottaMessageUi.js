// Pure helpers behind the WhatsApp-style message thread (day pills, emoji-only
// bubbles, document cards, albums and voice-note autoplay). Kept free of Vue
// and the store so they are cheap to test.

const BRAZIL_TIME_ZONE = 'America/Sao_Paulo';
const DAY_MS = 24 * 60 * 60 * 1000;

let formatters;
const getFormatters = () => {
  if (!formatters) {
    formatters = {
      parts: new Intl.DateTimeFormat('en-CA', {
        timeZone: BRAZIL_TIME_ZONE,
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
      }),
      weekday: new Intl.DateTimeFormat('pt-BR', {
        timeZone: BRAZIL_TIME_ZONE,
        weekday: 'long',
      }),
    };
  }
  return formatters;
};

const toDate = value => {
  if (value instanceof Date) return value;
  const number = Number(value);
  if (!Number.isFinite(number) || number <= 0) return null;
  // Chatwoot sends Unix seconds; accept milliseconds too.
  return new Date(number < 1e12 ? number * 1000 : number);
};

const dayParts = date =>
  Object.fromEntries(
    getFormatters()
      .parts.formatToParts(date)
      .filter(part => part.type !== 'literal')
      .map(part => [part.type, part.value])
  );

const dayNumber = parts =>
  Date.UTC(Number(parts.year), Number(parts.month) - 1, Number(parts.day)) /
  DAY_MS;

// The list asks for the day of every message several times per render, and
// Intl is slow: the answer for a given time never changes.
const MAX_DAY_KEYS = 5000;
const dayKeys = new Map();

/** Calendar day (Brasília time) of a message, as `yyyy-mm-dd`. */
export const messageDayKey = time => {
  const date = toDate(time);
  if (!date) return '';
  const at = date.getTime();
  const known = dayKeys.get(at);
  if (known) return known;
  const parts = dayParts(date);
  const key = `${parts.year}-${parts.month}-${parts.day}`;
  if (dayKeys.size >= MAX_DAY_KEYS) dayKeys.clear();
  dayKeys.set(at, key);
  return key;
};

/**
 * WhatsApp day divider: "Hoje", "Ontem", the weekday for the last 7 days,
 * otherwise dd/mm/aaaa. Days are counted in Brasília time.
 */
export const dayDividerLabel = (time, now = new Date()) => {
  const date = toDate(time);
  if (!date) return '';
  const parts = dayParts(date);
  const difference = dayNumber(dayParts(now)) - dayNumber(parts);

  if (difference === 0) return 'Hoje';
  if (difference === 1) return 'Ontem';
  if (difference > 1 && difference < 7) {
    const weekday = getFormatters().weekday.format(date);
    return weekday.charAt(0).toUpperCase() + weekday.slice(1);
  }
  return `${parts.day}/${parts.month}/${parts.year}`;
};

/**
 * Splits a message list into day groups, each with its divider label. The
 * original index is kept so grouping decisions can still look at neighbours.
 */
export const groupMessagesByDay = (messages, now = new Date()) => {
  const groups = [];
  messages.forEach((message, index) => {
    const key = messageDayKey(message.createdAt) || 'unknown';
    const last = groups[groups.length - 1];
    if (last && last.key === key) {
      last.items.push({ message, index });
      return;
    }
    groups.push({
      key,
      // Messages are ordered by arrival, so a backdated one can open a second,
      // non-adjacent group for the same day: the first message id keeps the
      // v-for key unique.
      id: `${key}-${message.id ?? index}`,
      label: dayDividerLabel(message.createdAt, now),
      items: [{ message, index }],
    });
  });
  return groups;
};

// One emoji "grapheme": a pictographic base with optional skin tone,
// variation selector and ZWJ sequences, or a flag (pair of regional letters)
// or a keycap.
const EMOJI_UNIT =
  '(?:\\p{Regional_Indicator}{2}|[0-9#*]\\uFE0F?\\u20E3|\\p{Extended_Pictographic}(?:\\uFE0F|\\p{Emoji_Modifier})?(?:\\u200D\\p{Extended_Pictographic}(?:\\uFE0F|\\p{Emoji_Modifier})?)*)';
const EMOJI_ONLY = new RegExp(`^(?:${EMOJI_UNIT}\\s*){1,3}$`, 'u');
const EMOJI_GLOBAL = new RegExp(EMOJI_UNIT, 'gu');

/**
 * Number of emoji when a message is made only of 1–3 emoji (WhatsApp shows
 * those large, without a bubble); 0 otherwise.
 */
export const emojiOnlyCount = text => {
  if (typeof text !== 'string') return 0;
  const trimmed = text.trim();
  if (!trimmed || trimmed.length > 40) return 0;
  if (!EMOJI_ONLY.test(trimmed)) return 0;
  return (trimmed.match(EMOJI_GLOBAL) || []).length;
};

/** WhatsApp-like file size: "845 B", "245 kB", "1,2 MB". */
export const formatFileSize = bytes => {
  const size = Number(bytes);
  if (!Number.isFinite(size) || size <= 0) return '';
  if (size < 1024) return `${Math.round(size)} B`;
  if (size < 1024 * 1024) return `${Math.max(1, Math.round(size / 1024))} kB`;
  return `${(size / (1024 * 1024)).toFixed(1).replace('.', ',')} MB`;
};

/** "PDF · 3 páginas · 245 kB" (parts that are unknown are left out). */
export const documentMetaLine = ({ extension = '', pages = 0, size = 0 }) => {
  const pageCount = Number(pages) || 0;
  const pageLabel =
    pageCount > 0
      ? `${pageCount} ${pageCount === 1 ? 'página' : 'páginas'}`
      : '';
  return [String(extension).toUpperCase(), pageLabel, formatFileSize(size)]
    .filter(Boolean)
    .join(' · ');
};

/**
 * Shortens a long file name in the middle and keeps the extension, as
 * WhatsApp does: "Contrato de prest…ço final.pdf".
 */
export const middleEllipsis = (name, max = 32) => {
  const text = String(name || '');
  if (text.length <= max) return text;
  const dot = text.lastIndexOf('.');
  const extension = dot > 0 && text.length - dot <= 6 ? text.slice(dot) : '';
  const base = extension ? text.slice(0, dot) : text;
  const room = Math.max(4, max - extension.length - 1);
  const head = Math.ceil(room * 0.6);
  const tail = room - head;
  return `${base.slice(0, head).trimEnd()}…${tail ? base.slice(-tail).trimStart() : ''}${extension}`;
};

/**
 * Page count read from the raw PDF text (no PDF engine needed). Uses the
 * page tree's /Count; falls back to counting page objects. 0 when unknown
 * (e.g. the tree lives in a compressed object stream).
 */
export const countPdfPages = source => {
  if (typeof source !== 'string' || !source.startsWith('%PDF')) return 0;
  let best = 0;
  const treePattern = /\/Type\s*\/Pages\b[^>]*?\/Count\s+(\d+)/g;
  const countFirstPattern = /\/Count\s+(\d+)[^>]*?\/Type\s*\/Pages\b/g;
  [treePattern, countFirstPattern].forEach(pattern => {
    let match = pattern.exec(source);
    while (match) {
      best = Math.max(best, Number(match[1]) || 0);
      match = pattern.exec(source);
    }
  });
  if (best) return best;
  return (source.match(/\/Type\s*\/Page(?![a-zA-Z])/g) || []).length;
};

const FILE_KINDS = {
  pdf: { kind: 'pdf', icon: 'i-lucide-file-text' },
  doc: { kind: 'doc', icon: 'i-lucide-file-text' },
  docx: { kind: 'doc', icon: 'i-lucide-file-text' },
  odt: { kind: 'doc', icon: 'i-lucide-file-text' },
  rtf: { kind: 'doc', icon: 'i-lucide-file-text' },
  txt: { kind: 'doc', icon: 'i-lucide-file-text' },
  xls: { kind: 'sheet', icon: 'i-lucide-file-spreadsheet' },
  xlsx: { kind: 'sheet', icon: 'i-lucide-file-spreadsheet' },
  ods: { kind: 'sheet', icon: 'i-lucide-file-spreadsheet' },
  csv: { kind: 'sheet', icon: 'i-lucide-file-spreadsheet' },
  ppt: { kind: 'slides', icon: 'i-lucide-presentation' },
  pptx: { kind: 'slides', icon: 'i-lucide-presentation' },
  odp: { kind: 'slides', icon: 'i-lucide-presentation' },
  zip: { kind: 'archive', icon: 'i-lucide-file-archive' },
  rar: { kind: 'archive', icon: 'i-lucide-file-archive' },
  '7z': { kind: 'archive', icon: 'i-lucide-file-archive' },
  tar: { kind: 'archive', icon: 'i-lucide-file-archive' },
  gz: { kind: 'archive', icon: 'i-lucide-file-archive' },
};

/** Icon family of a document, by extension. */
export const fileKind = extension =>
  FILE_KINDS[String(extension || '').toLowerCase()] || {
    kind: 'other',
    icon: 'i-lucide-file',
  };

/**
 * Album grid for several photos of one message: up to 4 tiles, the last one
 * carrying "+N" when more are hidden.
 */
export const albumLayout = (count, maxTiles = 4) => {
  const total = Math.max(0, Number(count) || 0);
  const tiles = Math.min(total, maxTiles);
  return { tiles, hidden: Math.max(0, total - tiles) };
};

/**
 * WhatsApp plays the next voice note when one ends: first the next audio of
 * the same message, then the first audio of the very next message when it
 * comes from the same sender. `items` is the thread in order, one entry per
 * audio (`{ messageId, audioKey, senderKey }`) and one entry with no
 * `audioKey` for a message without audio. Returns `{ messageId, audioKey }`
 * of the audio to play, or null.
 */
export const selectNextVoiceNote = (items, current = {}) => {
  const same = (a, b) => a != null && b != null && String(a) === String(b);
  const index = items.findIndex(
    item =>
      same(item.messageId, current.messageId) &&
      same(item.audioKey, current.audioKey)
  );
  if (index < 0) return null;
  const playing = items[index];
  const next = items[index + 1];
  if (!next || next.audioKey == null) return null;
  const sameMessage = same(next.messageId, playing.messageId);
  if (!sameMessage) {
    if (!playing.senderKey || next.senderKey !== playing.senderKey) return null;
  }
  return { messageId: next.messageId, audioKey: next.audioKey };
};

// Reactions arrive from WhatsApp as their own message, "👍 [ reação ]",
// replying to the reacted message. WhatsApp shows them as a small pill on
// that message instead, so we fold them into it. An empty emoji means the
// reaction was removed. The latest reaction per side wins.
const REACTION_RE = /^\s*(\S*?)\s*\[\s*rea[cç][aã]o\s*\]\s*$/iu;

export const reactionEmojiOf = message => {
  const content = message?.content;
  const target = message?.contentAttributes?.inReplyTo;
  if (typeof content !== 'string' || !target) return null;
  const match = content.match(REACTION_RE);
  return match ? match[1] : null;
};

// A message that did not change keeps the same folded/unfolded object, so its
// bubble is not drawn again every time another message arrives.
const foldedCache = new WeakMap();
const unfoldedCache = new WeakMap();
const plainContentCache = new WeakMap();

export const foldReactionMessages = messages => {
  const byTarget = new Map();
  const visible = [];
  messages.forEach(message => {
    const emoji = reactionEmojiOf(message);
    if (emoji === null) {
      visible.push(message);
      return;
    }
    const target = message.contentAttributes.inReplyTo;
    const side = message.messageType === 0 ? 'customer' : 'us';
    const entry = byTarget.get(target) || {};
    entry[side] = emoji;
    byTarget.set(target, entry);
  });
  if (!byTarget.size) return messages;
  return visible.map(message => {
    const entry = byTarget.get(message.id);
    if (!entry) return message;
    const cached = foldedCache.get(message);
    if (
      cached &&
      cached.entry.customer === entry.customer &&
      cached.entry.us === entry.us
    ) {
      return cached.result;
    }
    const result = {
      ...message,
      contentAttributes: {
        ...message.contentAttributes,
        rottaFoldedReactions: entry,
      },
    };
    foldedCache.set(message, { entry, result });
    return result;
  });
};

// Uazapi delivers a WhatsApp reply as plain text, without the id of the
// quoted message: "> Autor\n> trecho citado\n\n---\n\n**Reply:**\nresposta".
// We show it as WhatsApp does (quote card above the answer, no "Reply:") and
// find the quoted message in the conversation by its text, so a click on the
// card jumps to it.
const QUOTED_REPLY_RE =
  /^((?:[ \t]*>[^\n]*(?:\n|$))+)\s*-{3,}\s*\n+\s*\*\*Reply:\*\*[ \t]*\n?([\s\S]*)$/;

const plainText = value =>
  String(value || '')
    .normalize('NFKD')
    .replace(/\p{M}/gu, '')
    .replace(/[*_~`>]/g, ' ')
    .replace(/^\s*\d+\.\s+/gm, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .toLowerCase();

export const parseQuotedReply = content => {
  if (typeof content !== 'string') return null;
  const match = content.match(QUOTED_REPLY_RE);
  if (!match) return null;
  const lines = match[1]
    .split('\n')
    .map(line => line.replace(/^[ \t]*>[ \t]?/, ''))
    .filter((line, index, all) => line.trim() || index < all.length - 1);
  const [author = '', ...rest] = lines;
  const quote = rest.join('\n').trim();
  return { author: author.trim(), quote, reply: match[2].trim() };
};

// Finding a quote reads the history backwards: normalize each text only once.
const plainContent = message => {
  const cached = plainContentCache.get(message);
  if (cached && cached.content === message.content) return cached.text;
  const text = plainText(message.content);
  plainContentCache.set(message, { content: message.content, text });
  return text;
};

const findQuotedMessage = (messages, index, quote) => {
  const needle = plainText(quote).slice(0, 80);
  if (needle.length < 2) return null;
  for (let i = index - 1; i >= 0; i -= 1) {
    const candidate = messages[i];
    const usable = !candidate?.private && candidate?.messageType !== 2;
    const text = usable && candidate ? plainContent(candidate) : '';
    if (text && (text.includes(needle) || needle.startsWith(text.slice(0, 80))))
      return candidate;
  }
  return null;
};

export const unfoldQuotedReplies = messages =>
  messages.map((message, index) => {
    if (message?.contentAttributes?.inReplyTo) return message;
    const parsed = parseQuotedReply(message?.content);
    if (!parsed || /reagiu a uma mensagem/i.test(parsed.reply)) return message;
    const original = findQuotedMessage(messages, index, parsed.quote);
    const cached = unfoldedCache.get(message);
    if (
      cached &&
      cached.originalId === original?.id &&
      cached.content === message.content
    ) {
      return cached.result;
    }
    const result = {
      ...message,
      content: parsed.reply,
      contentAttributes: {
        ...message.contentAttributes,
        ...(original ? { inReplyTo: original.id } : {}),
        rottaQuote: { author: parsed.author, content: parsed.quote },
      },
    };
    unfoldedCache.set(message, {
      originalId: original?.id,
      content: message.content,
      result,
    });
    return result;
  });
