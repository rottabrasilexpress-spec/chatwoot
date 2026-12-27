import { describe, expect, it } from 'vitest';
import {
  getMessageDisplayContent,
  getPreviewContent,
  isMediaArriving,
} from '../messageContent';

describe('messageContent', () => {
  it('keeps the reaction emoji and removes the provider label', () => {
    expect(getMessageDisplayContent('🥰 [ reação ]')).toBe('🥰');
    expect(getMessageDisplayContent('👍 [reaction]')).toBe('👍');
  });

  it('hides a media-only provider placeholder when an attachment exists', () => {
    expect(getMessageDisplayContent('[image]', [{ file_type: 'image' }])).toBe(
      ''
    );
    expect(getMessageDisplayContent('[audio]', [{ fileType: 'audio' }])).toBe(
      ''
    );
  });

  it('never shows the provider name of a media next to it', () => {
    [
      '📁 audiomessage',
      '[AudioMessage]',
      '📁 videomessage',
      '[VideoMessage]',
      '[ImageMessage]',
      '📁 stickermessage',
      '📁 documentmessage',
      '[DocumentMessage]',
      '[arquivo]',
    ].forEach(token =>
      expect(getMessageDisplayContent(token, [{ fileType: 'file' }])).toBe('')
    );
  });

  it('names the media in plain words while its file is missing', () => {
    expect(getMessageDisplayContent('📁 audiomessage')).toBe('🎤 Áudio');
    expect(getMessageDisplayContent('[VideoMessage]')).toBe('🎬 Vídeo');
    expect(getMessageDisplayContent('[LocationMessage]')).toBe(
      '📍 Localização'
    );
    expect(getMessageDisplayContent('[LiveLocationMessage]')).toBe(
      '📍 Localização'
    );
  });

  it('leaves what a person wrote alone', () => {
    ['📁 contrato assinado', '[urgente]', 'audiomessage', '📁'].forEach(text =>
      expect(getMessageDisplayContent(text, [{ fileType: 'file' }])).toBe(text)
    );
  });

  it('preserves a caption that contains a media token', () => {
    expect(
      getMessageDisplayContent('[image] veja a foto', [{ file_type: 'image' }])
    ).toBe('[image] veja a foto');
  });

  it('replaces a quoted raw media JSON with the media name', () => {
    const quoted =
      '> Lucas\n> {"URL":"https://mmg.whatsapp.net/x","mimetype":"image/jpeg","fileLength":"1"}\n\n---\n\n**Reply:**\n🙏 Reagiu a uma mensagem';
    const shown = getMessageDisplayContent(quoted);
    expect(shown).toContain('> 📷 Foto');
    expect(shown).not.toContain('mmg.whatsapp');
  });

  it('labels stickers, audio and unknown media', () => {
    expect(
      getMessageDisplayContent('> {"URL":"u","mimetype":"image/webp"}')
    ).toBe('> 🏷️ Figurinha');
    expect(getMessageDisplayContent('{"url":"u","mimetype":"audio/ogg"}')).toBe(
      '🎤 Áudio'
    );
    expect(getMessageDisplayContent('> {"directPath":"/v/t"}')).toBe(
      '> 📎 Mídia'
    );
  });

  it('keeps only the reply in the list preview', () => {
    expect(
      getPreviewContent('> Lucas\n> 📷 Foto\n\n---\n\n**Reply:**\nOi tudo bem')
    ).toBe('Oi tudo bem');
    expect(getPreviewContent('Texto comum')).toBe('Texto comum');
  });
});

describe('isMediaArriving', () => {
  const now = 1_800_000_000_000;
  const at = now / 1000;
  it('says the file is coming only while it may still come', () => {
    expect(isMediaArriving('[AudioMessage]', [], at - 5, now)).toBe(true);
    expect(isMediaArriving('[AudioMessage]', [{ id: 1 }], at - 5, now)).toBe(
      false
    );
    expect(isMediaArriving('[AudioMessage]', [], at - 600, now)).toBe(false);
    expect(isMediaArriving('[LocationMessage]', [], at - 5, now)).toBe(false);
    expect(isMediaArriving('Bom dia', [], at - 5, now)).toBe(false);
  });
});
