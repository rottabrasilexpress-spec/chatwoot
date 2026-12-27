import { BUS_EVENTS } from 'shared/constants/busEvents';
import { clientNotice } from '../hubClientNotice';

const video = (ok = true, type = 'video/mp4') => ({
  ok,
  headers: { get: () => type },
  blob: async () => new Blob(['x'], { type }),
});

describe('signingVideo', () => {
  let helper;
  let emitter;
  let answer;
  const field = request => answer(request);
  beforeEach(async () => {
    vi.resetModules();
    helper = await import('../signingVideo');
    ({ emitter } = await import('shared/helpers/mitt'));
    global.fetch = vi.fn().mockResolvedValue(video());
    emitter.on(BUS_EVENTS.ATTACH_TO_REPLY, field);
  });
  afterEach(() => emitter.off(BUS_EVENTS.ATTACH_TO_REPLY, field));

  it('adds the line of the video right after how to sign', () => {
    const text = clientNotice('contract', { name: 'Marina', doc: {} });
    const blocks = helper.withVideoLine(text).split('\n\n');
    const at = blocks.findIndex(block => block.startsWith('✍️'));
    expect(blocks[at + 1]).toMatch(/^🎬/);
    expect(blocks).toHaveLength(text.split('\n\n').length + 1);
    expect(helper.withVideoLine('Oi')).toBe('Oi');
    expect(helper.VIDEO_CAPTION + helper.withVideoLine(text)).not.toMatch(
      /—|att, ?rotta/i
    );
  });

  it('leaves the video in the field and downloads it only once', async () => {
    const got = [];
    answer = request => {
      got.push(request);
      Object.assign(request, { state: 'attached', captioned: true });
    };
    const first = await helper.putSigningVideo({ conversationId: 7 });
    await helper.putSigningVideo({ conversationId: 7, caption: 'Texto' });
    expect(first).toEqual({ ok: true, notice: expect.stringMatching(/envie/) });
    expect(got[0]).toMatchObject({
      conversationId: 7,
      caption: helper.VIDEO_CAPTION,
    });
    expect(got[0].file).toMatchObject({
      name: 'como-assinar-o-contrato.mp4',
      type: 'video/mp4',
    });
    expect(got[1].caption).toBe('Texto');
    expect(fetch).toHaveBeenCalledTimes(1);
  });

  it('tells when the text stayed, when it repeats and when it cannot', async () => {
    const say = async state => {
      answer = request => Object.assign(request, state);
      return helper.putSigningVideo({ conversationId: 7 });
    };
    expect((await say({ state: 'attached' })).notice).toMatch(/já estava lá/);
    expect((await say({ state: 'repeated' })).ok).toBe(true);
    expect((await say({ state: 'closed' })).ok).toBe(false);
    expect((await say({})).ok).toBe(false);
  });

  it('never attaches a page of error, and tries again later', async () => {
    answer = vi.fn();
    fetch.mockResolvedValueOnce(video(true, 'text/html'));
    expect((await helper.putSigningVideo({ conversationId: 7 })).ok).toBe(
      false
    );
    expect(answer).not.toHaveBeenCalled();
    answer = request => Object.assign(request, { state: 'attached' });
    expect((await helper.putSigningVideo({ conversationId: 7 })).ok).toBe(true);
  });
});
