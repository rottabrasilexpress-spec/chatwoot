import ReplyBottomPanel from './ReplyBottomPanel.vue';

const { showMicInsteadOfSend, showSendButton } = ReplyBottomPanel.computed;

const panel = (overrides = {}) => {
  const ctx = {
    isNote: false,
    isOnPrivateNote: false,
    isAudioRecorderVisible: false,
    isRecordingAudio: false,
    showAudioRecorderButton: true,
    isComposerEmpty: true,
    ...overrides,
  };
  ctx.showMicInsteadOfSend = showMicInsteadOfSend.call(ctx);
  ctx.showSendButton = showSendButton.call(ctx);
  return ctx;
};

describe('ReplyBottomPanel send ↔ mic swap', () => {
  it('shows the mic instead of send when the composer is empty', () => {
    const ctx = panel();
    expect(ctx.showMicInsteadOfSend).toBe(true);
    expect(ctx.showSendButton).toBe(false);
  });

  it('shows send as soon as there is text or an attachment', () => {
    const ctx = panel({ isComposerEmpty: false });
    expect(ctx.showMicInsteadOfSend).toBe(false);
    expect(ctx.showSendButton).toBe(true);
  });

  it('keeps the normal send button on private notes', () => {
    expect(panel({ isNote: true }).showSendButton).toBe(true);
    expect(panel({ isOnPrivateNote: true }).showMicInsteadOfSend).toBe(false);
  });

  it('keeps send when the channel has no voice recorder', () => {
    const ctx = panel({ showAudioRecorderButton: false });
    expect(ctx.showMicInsteadOfSend).toBe(false);
    expect(ctx.showSendButton).toBe(true);
  });

  it('hides both while the voice-note bar is open (it has its own send)', () => {
    const ctx = panel({ isAudioRecorderVisible: true, isRecordingAudio: true });
    expect(ctx.showMicInsteadOfSend).toBe(false);
    expect(ctx.showSendButton).toBe(false);
  });
});
