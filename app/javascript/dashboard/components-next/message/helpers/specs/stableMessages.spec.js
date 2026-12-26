import {
  foldReactionMessages,
  messageDayKey,
  unfoldQuotedReplies,
} from '../rottaMessageUi';

const msg = (id, content, extra = {}) => ({
  id,
  content,
  messageType: 1,
  contentAttributes: {},
  ...extra,
});
const reaction = (id, emoji) =>
  msg(id, `${emoji} [ reação ]`, { contentAttributes: { inReplyTo: 1 } });
const QUOTE = '> Rotta\n> Fechamos no valor\n\n---\n\n**Reply:**\nVamos fechar';

describe('messages that did not change keep the same object', () => {
  it('keeps the reacted message until its reaction changes', () => {
    const list = [msg(1, 'Olá'), reaction(2, '👍')];
    const [first] = foldReactionMessages(list);
    expect(foldReactionMessages([...list, msg(3, 'Oi')])[0]).toBe(first);

    const [changed] = foldReactionMessages([...list, reaction(4, '❤️')]);
    expect(changed).not.toBe(first);
    expect(changed.contentAttributes.rottaFoldedReactions.us).toBe('❤️');
  });

  it('shows an edited message even with the same reaction', () => {
    const hand = reaction(2, '👍');
    foldReactionMessages([msg(1, 'Olá'), hand]);
    const [edited] = foldReactionMessages([msg(1, 'Olá, tudo bem?'), hand]);
    expect(edited.content).toBe('Olá, tudo bem?');
  });

  it('keeps the answer until the quoted message is loaded', () => {
    const answer = msg(9, QUOTE, { messageType: 0 });
    const [alone] = unfoldQuotedReplies([answer]);
    expect(unfoldQuotedReplies([answer, msg(10, 'Oi')])[0]).toBe(alone);

    const [, linked] = unfoldQuotedReplies([
      msg(1, 'Fechamos no valor'),
      answer,
    ]);
    expect(linked.contentAttributes.inReplyTo).toBe(1);
  });
});

describe('messageDayKey', () => {
  it('gives the same Brasília day on every read', () => {
    const at = new Date('2026-12-15T01:30:00Z').getTime() / 1000;
    expect(messageDayKey(at)).toBe('2026-12-14');
    expect(messageDayKey(at)).toBe('2026-12-14');
    expect(messageDayKey(at + 7200)).toBe('2026-12-15');
  });
});
