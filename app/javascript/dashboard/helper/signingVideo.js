import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';

// The video that shows the client how to sign the contract on the phone. It is
// served with the chat; a new cut gets a new name, so nobody keeps the old one.
export const SIGNING_VIDEO = {
  url: '/brand-assets/app/como-assinar-v1.mp4',
  poster: '/brand-assets/app/como-assinar-v1.jpg',
  name: 'como-assinar-o-contrato.mp4',
  length: '1:32',
};
export const VIDEO_CAPTION =
  'Esse vídeo mostra como assinar o contrato pelo celular, passo a passo. Qualquer dúvida, me chama aqui. 😊';
const VIDEO_LINE = '🎬 No vídeo eu mostro cada passo, é só acompanhar.';

// The text of the notice when the video goes with it: the line comes right
// after "how to sign".
export const withVideoLine = text => {
  const blocks = String(text || '').split('\n\n');
  const at = blocks.findIndex(block => block.startsWith('✍️'));
  if (at < 0) return text;
  return [...blocks.slice(0, at + 1), VIDEO_LINE, ...blocks.slice(at + 1)].join(
    '\n\n'
  );
};

// Downloaded once, only when somebody uses it. The same date in every copy lets
// the message field notice that the video is already there.
let loading = null;
export const signingVideoFile = () => {
  loading ||= fetch(SIGNING_VIDEO.url)
    .then(response => {
      const type = response.headers.get('content-type') || '';
      if (!response.ok || !type.includes('video')) throw new Error('video');
      return response.blob();
    })
    .then(
      blob =>
        new File([blob], SIGNING_VIDEO.name, {
          type: 'video/mp4',
          lastModified: 1,
        })
    )
    .catch(error => {
      loading = null;
      throw error;
    });
  return loading;
};

// Leaves the video, and the text when the field is empty, waiting in the open
// conversation: sending is always the agent's click. Returns what to tell them.
export const putSigningVideo = async ({
  conversationId,
  caption = VIDEO_CAPTION,
}) => {
  let file;
  try {
    file = await signingVideoFile();
  } catch {
    return { ok: false, notice: 'O vídeo não carregou. Tente de novo.' };
  }
  const request = {
    conversationId,
    file,
    caption,
    state: '',
    captioned: false,
  };
  emitter.emit(BUS_EVENTS.ATTACH_TO_REPLY, request);
  if (request.state === 'repeated')
    return { ok: true, notice: 'O vídeo já está no campo de mensagem.' };
  if (request.state !== 'attached')
    return {
      ok: false,
      notice:
        'O campo de mensagem desta conversa não aceita arquivos agora. Abra a conversa e tente de novo.',
    };
  return {
    ok: true,
    notice: request.captioned
      ? 'Vídeo e mensagem no campo. Confira e envie.'
      : 'Vídeo no campo. O texto que já estava lá ficou como você deixou.',
  };
};
