import {
  albumLayout,
  countPdfPages,
  dayDividerLabel,
  documentMetaLine,
  emojiOnlyCount,
  fileKind,
  foldReactionMessages,
  formatFileSize,
  groupMessagesByDay,
  middleEllipsis,
  reactionEmojiOf,
  selectNextVoiceNote,
} from '../rottaMessageUi';

// 15 Dec 2026, 15:00 in Brasília (UTC-3).
const NOW = new Date('2026-12-15T18:00:00Z');
const at = iso => new Date(iso).getTime() / 1000;

describe('dayDividerLabel', () => {
  it('uses Hoje and Ontem for the last two days', () => {
    expect(dayDividerLabel(at('2026-12-15T12:00:00Z'), NOW)).toBe('Hoje');
    expect(dayDividerLabel(at('2026-12-14T12:00:00Z'), NOW)).toBe('Ontem');
  });

  it('counts days in Brasília time, not UTC', () => {
    // 01:30 UTC on the 15th is still 22:30 on the 14th in Brasília.
    expect(dayDividerLabel(at('2026-12-15T01:30:00Z'), NOW)).toBe('Ontem');
  });

  it('shows the weekday within the last week', () => {
    expect(dayDividerLabel(at('2026-12-11T12:00:00Z'), NOW)).toBe(
      'Sexta-feira'
    );
    expect(dayDividerLabel(at('2026-12-09T12:00:00Z'), NOW)).toBe(
      'Quarta-feira'
    );
  });

  it('shows dd/mm/aaaa for older days', () => {
    expect(dayDividerLabel(at('2026-12-08T12:00:00Z'), NOW)).toBe('08/12/2026');
    expect(dayDividerLabel(at('2025-01-02T12:00:00Z'), NOW)).toBe('02/01/2025');
  });

  it('accepts milliseconds and ignores invalid input', () => {
    expect(dayDividerLabel(NOW.getTime(), NOW)).toBe('Hoje');
    expect(dayDividerLabel(null, NOW)).toBe('');
  });
});

describe('groupMessagesByDay', () => {
  it('gives a backdated, non-adjacent group of the same day a unique id', () => {
    const groups = groupMessagesByDay(
      [
        { id: 1, createdAt: at('2026-12-14T12:00:00Z') },
        { id: 2, createdAt: at('2026-12-15T12:00:00Z') },
        { id: 3, createdAt: at('2026-12-14T20:00:00Z') },
      ],
      NOW
    );
    expect(groups.map(group => group.key)).toEqual([
      '2026-12-14',
      '2026-12-15',
      '2026-12-14',
    ]);
    expect(new Set(groups.map(group => group.id)).size).toBe(3);
  });

  it('keeps order and the original index inside each day', () => {
    const messages = [
      { id: 1, createdAt: at('2026-12-14T12:00:00Z') },
      { id: 2, createdAt: at('2026-12-14T13:00:00Z') },
      { id: 3, createdAt: at('2026-12-15T12:00:00Z') },
    ];
    const groups = groupMessagesByDay(messages, NOW);
    expect(groups.map(group => group.label)).toEqual(['Ontem', 'Hoje']);
    expect(groups[0].items.map(item => item.index)).toEqual([0, 1]);
    expect(groups[1].items[0].message.id).toBe(3);
  });
});

describe('emojiOnlyCount', () => {
  it('detects one to three emoji', () => {
    expect(emojiOnlyCount('👍')).toBe(1);
    expect(emojiOnlyCount(' 😂😂 ')).toBe(2);
    expect(emojiOnlyCount('❤️ 🙏 😮')).toBe(3);
  });

  it('treats ZWJ sequences, skin tones and flags as one emoji', () => {
    expect(emojiOnlyCount('👨‍👩‍👧')).toBe(1);
    expect(emojiOnlyCount('👍🏽')).toBe(1);
    expect(emojiOnlyCount('🇧🇷')).toBe(1);
  });

  it('rejects text, four or more emoji and empty values', () => {
    expect(emojiOnlyCount('ok 👍')).toBe(0);
    expect(emojiOnlyCount('😂😂😂😂')).toBe(0);
    expect(emojiOnlyCount('123')).toBe(0);
    expect(emojiOnlyCount('')).toBe(0);
    expect(emojiOnlyCount(null)).toBe(0);
  });
});

describe('document helpers', () => {
  it('formats sizes like WhatsApp', () => {
    expect(formatFileSize(845)).toBe('845 B');
    expect(formatFileSize(245 * 1024)).toBe('245 kB');
    expect(formatFileSize(1.25 * 1024 * 1024)).toBe('1,3 MB');
    expect(formatFileSize(0)).toBe('');
  });

  it('builds the PDF meta line and leaves unknown parts out', () => {
    expect(
      documentMetaLine({ extension: 'pdf', pages: 3, size: 245 * 1024 })
    ).toBe('PDF · 3 páginas · 245 kB');
    expect(documentMetaLine({ extension: 'pdf', pages: 1, size: 0 })).toBe(
      'PDF · 1 página'
    );
    expect(documentMetaLine({ extension: 'xlsx', size: 2048 })).toBe(
      'XLSX · 2 kB'
    );
  });

  it('shortens long names in the middle and keeps the extension', () => {
    const name = 'Contrato de prestação de serviço mudança final.pdf';
    const short = middleEllipsis(name, 30);
    expect(short.length).toBeLessThanOrEqual(30);
    expect(short.endsWith('final.pdf')).toBe(true);
    expect(short).toContain('…');
    expect(middleEllipsis('curto.pdf', 30)).toBe('curto.pdf');
  });

  it('reads the page count from the PDF page tree', () => {
    const pdf =
      '%PDF-1.4\n1 0 obj << /Type /Pages /Kids [3 0 R 4 0 R 5 0 R] /Count 3 >> endobj\n3 0 obj << /Type /Page /Parent 1 0 R >> endobj';
    expect(countPdfPages(pdf)).toBe(3);
    expect(
      countPdfPages('%PDF-1.7 << /Count 12 /Kids [] /Type /Pages >>')
    ).toBe(12);
    expect(countPdfPages('%PDF-1.3 << /Type /Page >> << /Type /Page >>')).toBe(
      2
    );
    expect(countPdfPages('not a pdf')).toBe(0);
  });

  it('maps extensions to an icon family', () => {
    expect(fileKind('XLSX').kind).toBe('sheet');
    expect(fileKind('docx').kind).toBe('doc');
    expect(fileKind('zip').kind).toBe('archive');
    expect(fileKind('pdf').kind).toBe('pdf');
    expect(fileKind('bin').kind).toBe('other');
  });
});

describe('albumLayout', () => {
  it('shows up to four tiles and counts the rest', () => {
    expect(albumLayout(2)).toEqual({ tiles: 2, hidden: 0 });
    expect(albumLayout(4)).toEqual({ tiles: 4, hidden: 0 });
    expect(albumLayout(7)).toEqual({ tiles: 4, hidden: 3 });
  });
});

describe('selectNextVoiceNote', () => {
  const thread = [
    { messageId: 1, audioKey: 'a1', senderKey: 'contact:9' },
    { messageId: 2, audioKey: 'a2', senderKey: 'contact:9' },
    { messageId: 2, audioKey: 'a3', senderKey: 'contact:9' },
    { messageId: 3, audioKey: null, senderKey: 'contact:9' },
    { messageId: 4, audioKey: 'a4', senderKey: 'contact:9' },
    { messageId: 5, audioKey: 'a5', senderKey: 'user:1' },
  ];
  const next = (messageId, audioKey) =>
    selectNextVoiceNote(thread, { messageId, audioKey });

  it('plays the next voice note from the same sender', () => {
    expect(next(1, 'a1')).toEqual({ messageId: 2, audioKey: 'a2' });
  });

  it('plays the next audio of the same message before moving on', () => {
    expect(next(2, 'a2')).toEqual({ messageId: 2, audioKey: 'a3' });
  });

  it('stops at a message that is not a voice note', () => {
    expect(next(2, 'a3')).toBeNull();
  });

  it('stops when the sender changes or the thread ends', () => {
    expect(next(4, 'a4')).toBeNull();
    expect(next(5, 'a5')).toBeNull();
    expect(next(99, 'x')).toBeNull();
  });
});

describe('foldReactionMessages', () => {
  const msg = (id, content, extra = {}) => ({
    id,
    content,
    messageType: 1,
    contentAttributes: {},
    ...extra,
  });

  it('hides "[ reação ]" messages and attaches them to the reacted one', () => {
    const list = [
      msg(1, 'Olá'),
      msg(2, '👍 [ reação ]', { contentAttributes: { inReplyTo: 1 } }),
      msg(3, '❤️ [ reação ]', {
        messageType: 0,
        contentAttributes: { inReplyTo: 1 },
      }),
    ];
    const out = foldReactionMessages(list);
    expect(out.map(m => m.id)).toEqual([1]);
    expect(out[0].contentAttributes.rottaFoldedReactions).toEqual({
      us: '👍',
      customer: '❤️',
    });
  });

  it('keeps the latest reaction and treats an empty one as removed', () => {
    const list = [
      msg(1, 'Oi'),
      msg(2, '😂 [ reação ]', {
        messageType: 0,
        contentAttributes: { inReplyTo: 1 },
      }),
      msg(3, '[ reação ]', {
        messageType: 0,
        contentAttributes: { inReplyTo: 1 },
      }),
    ];
    expect(
      foldReactionMessages(list)[0].contentAttributes.rottaFoldedReactions
    ).toEqual({ customer: '' });
  });

  it('leaves normal messages and text without a reply untouched', () => {
    const list = [msg(1, 'ok [ reação ] não'), msg(2, '👍 [ reação ]')];
    expect(foldReactionMessages(list)).toBe(list);
    expect(reactionEmojiOf(list[1])).toBeNull();
  });
});
