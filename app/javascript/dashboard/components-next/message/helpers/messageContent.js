import { inlineFinanceSignature } from 'dashboard/helper/rottaFinanceSignature';

const REACTION_LABEL_PATTERN = /\s*\[\s*(?:reação|reaction)\s*\]\s*$/iu;
const MEDIA_PLACEHOLDER_PATTERN =
  /^\[\s*(?:audio|image|video|document|file)\s*\]$/i;

/**
 * Removes provider presentation tokens while preserving real captions.
 * Uazapi can persist a reaction as "🥰 [reação]" and media captions as
 * "[image]"/"[audio]" alongside a real attachment.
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

  if (
    hasAttachment &&
    MEDIA_PLACEHOLDER_PATTERN.test(withoutReactionLabel.trim())
  ) {
    return '';
  }

  return withoutReactionLabel.trimEnd();
};
