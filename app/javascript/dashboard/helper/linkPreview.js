import RottaHubAPI from 'dashboard/api/rottaHub';

// The first web link in a message, as WhatsApp previews it. Trailing
// punctuation that closes a sentence is not part of the link.
const LINK = /\bhttps?:\/\/[^\s<>"'`]+/i;
const TRAILING = /[).,;:!?\]}*_~]+$/;

export const firstLink = text => {
  const match = String(text || '').match(LINK);
  if (!match) return '';
  let link = match[0];
  // Keep a closing bracket that belongs to the link, e.g. wiki/Foo_(bar).
  while (TRAILING.test(link)) {
    const opens = link.split('(').length - 1;
    const closes = link.split(')').length - 1;
    if (link.endsWith(')') && opens >= closes) break;
    link = link.slice(0, -1);
  }
  try {
    const url = new URL(link);
    return /^https?:$/.test(url.protocol) && url.hostname.includes('.')
      ? url.toString()
      : '';
  } catch (error) {
    return '';
  }
};

export const linkHost = link => {
  try {
    return new URL(link).hostname.replace(/^www\./, '');
  } catch (error) {
    return '';
  }
};

// One request per link for the whole session, shared by every bubble.
const cache = new Map();

export const loadLinkPreview = link => {
  if (!cache.has(link)) {
    const request = (async () => {
      const response = await RottaHubAPI.linkPreview(link);
      if (response?.status !== 200 || !response.data) return null;
      const preview = { ...response.data, image: '' };
      if (preview.has_image) {
        try {
          const picture = await RottaHubAPI.linkPreviewImage(link);
          const blob = picture?.data;
          if (
            blob instanceof Blob &&
            blob.size &&
            blob.type.startsWith('image/')
          )
            preview.image = URL.createObjectURL(blob);
        } catch (error) {
          // The text part of the preview still shows.
        }
      }
      return preview;
    })().catch(() => {
      cache.delete(link);
      return null;
    });
    cache.set(link, request);
  }
  return cache.get(link);
};

export const clearLinkPreviewCache = () => cache.clear();
