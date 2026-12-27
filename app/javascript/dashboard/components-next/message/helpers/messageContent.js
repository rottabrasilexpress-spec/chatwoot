import { inlineFinanceSignature } from 'dashboard/helper/rottaFinanceSignature';

const REACTION_LABEL_PATTERN = /\s*\[\s*(?:reação|reaction)\s*\]\s*$/iu;

// What Uazapi writes in place of a text when the message is only media:
// "[audio]", "[AudioMessage]" and, when it answers another message,
// "📁 audiomessage". A real caption never has this shape.
const MEDIA_NAMES = [
  [/^(?:audio|áudio|ptt|voice)$/i, '🎤 Áudio'],
  [/^(?:image|imagem|foto)$/i, '📷 Foto'],
  [/^(?:video|vídeo|ptv|gif)$/i, '🎬 Vídeo'],
  [/^sticker$/i, '🏷️ Figurinha'],
  [/^(?:document|documentwithcaption|documento)$/i, '📄 Documento'],
  [/^(?:live)?location$/i, '📍 Localização'],
  [/^contacts?(?:array)?$/i, '👤 Contato'],
  [/^(?:file|arquivo|media|mídia)$/i, '📎 Arquivo'],
];
const MEDIA_TOKEN = /^(?:\[\s*([\p{L}]+?)\s*\]|📁\s*([\p{L}]+?message))$/iu;

export const mediaPlaceholder = content => {
  const [, bracketed, foldered] =
    String(content ?? '')
      .trim()
      .match(MEDIA_TOKEN) || [];
  const name = (bracketed || foldered || '').replace(/message$/i, '');
  return MEDIA_NAMES.find(([pattern]) => pattern.test(name))?.[1] || '';
};

// The file of a client's media comes a few seconds after the message itself.
const FILE_LABELS = MEDIA_NAMES.map(([, label]) => label).filter(
  label => !/Localização|Contato/.test(label)
);
export const ARRIVING_MS = 3 * 60 * 1000;
export const isMediaArriving = (
  content,
  attachments,
  createdAt,
  now = Date.now()
) =>
  !attachments?.length &&
  FILE_LABELS.includes(mediaPlaceholder(content)) &&
  now - createdAt * 1000 < ARRIVING_MS;

/**
 * Removes provider presentation tokens while preserving real captions.
 * Uazapi can persist a reaction as "🥰 [reação]" and media without a caption
 * as a token (see MEDIA_NAMES) alongside a real attachment.
 */
// Uazapi às vezes cita uma mídia colando o JSON bruto dela ({"URL":"https://
// mmg.whatsapp.net/…","mimetype":"image/jpeg",…}). Trocamos a linha pelo
// nome da mídia, como o WhatsApp mostra.
const MEDIA_JSON_LINE =
  /^(\s*>?\s*)\{.*"(?:URL|url|directPath|mediaKey)"\s*:.*$/;

const mediaLabelFor = line => {
  const mime = (line.match(/"mimetype"\s*:\s*"([^"]+)"/i) || [])[1] || '';
  if (/webp/i.test(mime)) return '🏷️ Figurinha';
  if (/^image\//i.test(mime)) return '📷 Foto';
  if (/^video\//i.test(mime)) return '🎬 Vídeo';
  if (/^audio\//i.test(mime)) return '🎤 Áudio';
  if (mime) return '📄 Documento';
  return '📎 Mídia';
};

export const replaceRawMediaJson = content =>
  content
    .split('\n')
    .map(line => {
      const match = line.match(MEDIA_JSON_LINE);
      return match ? `${match[1]}${mediaLabelFor(line)}` : line;
    })
    .join('\n');

// Resposta citada da Uazapi: "> citação\n\n---\n\n**Reply:**\nresposta".
// Na lista de conversas basta a resposta.
const QUOTED_REPLY_PATTERN = /^[\s\S]*?\n-{3,}\s*\n+\s*\*\*Reply:\*\*\s*\n?/;

// "View once" media never reaches a linked device such as the Uazapi API:
// only an "[Undecryptable] [media] [view_once] …" notice arrives.
const VIEW_ONCE_PATTERN = /^\s*\[Undecryptable\][^\n]*\[view_once\]/i;
export const isViewOnceNotice = content =>
  typeof content === 'string' && VIEW_ONCE_PATTERN.test(content);

export const getPreviewContent = content => {
  if (isViewOnceNotice(content)) return '⓵ Mídia de visualização única';
  return typeof content === 'string'
    ? inlineFinanceSignature(content.replace(QUOTED_REPLY_PATTERN, ''))
    : content;
};

export const getMessageDisplayContent = (content, attachments = []) => {
  if (typeof content !== 'string') return '';

  const withoutReactionLabel = replaceRawMediaJson(content).replace(
    REACTION_LABEL_PATTERN,
    ''
  );
  const hasAttachment = Array.isArray(attachments) && attachments.length > 0;

  // The player, the photo or the file already says what it is. Without one
  // (still arriving, or a location) its name is shown, never the raw token.
  const media = mediaPlaceholder(withoutReactionLabel);
  if (media) return hasAttachment ? '' : media;

  return withoutReactionLabel.trimEnd();
};
