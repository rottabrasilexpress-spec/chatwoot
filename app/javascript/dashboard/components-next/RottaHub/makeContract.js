// Which attachments of a message can start a contract in the hub: images and
// PDFs up to 20 MB (the hub's private storage accepts PDF, JPG, PNG, WebP).
export const CONTRACT_MAX_BYTES = 20 * 1024 * 1024;
const IMAGE_EXTENSIONS = ['jpg', 'jpeg', 'png', 'webp'];

const extensionOf = attachment =>
  String(
    attachment?.extension ||
      String(attachment?.dataUrl || attachment?.data_url || '')
        .split('?')[0]
        .split('.')
        .pop() ||
      ''
  )
    .toLowerCase()
    .replace(/^\./, '');

const contentTypeOf = attachment =>
  String(
    attachment?.contentType || attachment?.content_type || ''
  ).toLowerCase();

const nameOf = (attachment, extension) => {
  const url = String(attachment?.dataUrl || attachment?.data_url || '');
  const fromUrl = decodeURIComponent(url.split('?')[0].split('/').pop() || '');
  return fromUrl || `documento.${extension || 'pdf'}`;
};

export const contractDocuments = (attachments = []) =>
  (attachments || [])
    .flatMap(attachment => {
      const extension = extensionOf(attachment);
      const type = contentTypeOf(attachment);
      const fileType = attachment?.fileType || attachment?.file_type;
      const isPdf = type === 'application/pdf' || extension === 'pdf';
      const isImage =
        ['image/jpeg', 'image/jpg', 'image/png', 'image/webp'].includes(type) ||
        (fileType === 'image' &&
          (!type || IMAGE_EXTENSIONS.includes(extension)));
      const size = Number(attachment?.fileSize || attachment?.file_size) || 0;
      if (!(isPdf || isImage) || size > CONTRACT_MAX_BYTES) return [];
      return [
        { id: attachment.id, name: nameOf(attachment, extension), size, isPdf },
      ];
    })
    .slice(0, 5);

export const canMakeContract = ({ incoming, attachments }) =>
  Boolean(incoming) && contractDocuments(attachments).length > 0;
