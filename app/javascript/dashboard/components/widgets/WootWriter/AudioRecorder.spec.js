import { mount, flushPromises } from '@vue/test-utils';
import AudioRecorder from './AudioRecorder.vue';

const recorders = [];
const players = [];
const micState = { deny: false };

const makeEmitter = () => {
  const listeners = {};
  return {
    on: vi.fn((event, fn) => {
      (listeners[event] ||= new Set()).add(fn);
    }),
    emit: (event, ...args) => listeners[event]?.forEach(fn => fn(...args)),
  };
};

// Minimal stand-in for RecordPlugin backed by a MediaRecorder-like state.
const makeRecordPlugin = () => {
  const plugin = makeEmitter();
  plugin.state = 'inactive';
  plugin.micOn = false;
  plugin.startRecording = vi.fn(async () => {
    if (micState.deny) {
      const error = new Error('denied');
      error.name = 'NotAllowedError';
      throw error;
    }
    plugin.micOn = true;
    plugin.state = 'recording';
  });
  plugin.pauseRecording = vi.fn(() => {
    if (plugin.state !== 'recording') return;
    plugin.state = 'paused';
    plugin.emit('record-pause', new Blob(['partial'], { type: 'audio/webm' }));
  });
  plugin.resumeRecording = vi.fn(() => {
    if (plugin.state !== 'paused') return;
    plugin.state = 'recording';
    plugin.emit('record-resume');
  });
  plugin.stopRecording = vi.fn(() => {
    if (plugin.state === 'inactive') return;
    plugin.state = 'inactive';
    plugin.emit('record-end', new Blob(['full'], { type: 'audio/webm' }));
  });
  plugin.stopMic = vi.fn(() => {
    plugin.micOn = false;
  });
  plugin.destroy = vi.fn(() => {
    plugin.stopRecording();
    plugin.stopMic();
  });
  recorders.push(plugin);
  return plugin;
};

vi.mock('wavesurfer.js/dist/plugins/record.js', () => ({
  default: { create: () => makeRecordPlugin() },
}));

vi.mock('wavesurfer.js', () => ({
  default: {
    create: options => {
      const ws = makeEmitter();
      ws.options = options;
      ws.plugins = options.plugins || [];
      ws.playPause = vi.fn(() => ws.emit('play'));
      ws.destroy = vi.fn(() => ws.plugins.forEach(p => p.destroy()));
      if (!options.plugins) players.push(ws);
      return ws;
    },
  },
}));

vi.mock('./utils/audioConversionUtils', () => ({
  convertAudio: async blob => new Blob([blob], { type: 'audio/ogg' }),
}));

const mountRecorder = async (props = {}) => {
  const wrapper = mount(AudioRecorder, {
    props: { audioRecordFormat: 'audio/ogg', ...props },
    attachTo: document.body,
  });
  await flushPromises();
  return { wrapper, plugin: recorders[recorders.length - 1] };
};

describe('AudioRecorder (WhatsApp voice-note bar)', () => {
  beforeAll(() => {
    window.MediaRecorder = { isTypeSupported: () => true };
    URL.createObjectURL = () => 'blob:preview';
    URL.revokeObjectURL = () => {};
  });

  beforeEach(() => {
    recorders.length = 0;
    players.length = 0;
    micState.deny = false;
  });

  it('starts recording right away with a pulsing dot and m:ss timer', async () => {
    const { wrapper, plugin } = await mountRecorder();

    expect(plugin.startRecording).toHaveBeenCalledOnce();
    expect(wrapper.attributes('data-status')).toBe('recording');
    expect(wrapper.find('[data-test="voice-live-timer"]').text()).toContain(
      '0:00'
    );

    plugin.emit('record-progress', 83_400);
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-test="voice-live-timer"]').text()).toContain(
      '1:23'
    );
    expect(wrapper.emitted('recorderProgressChanged').at(-1)).toEqual(['1:23']);
    expect(wrapper.find('[data-test="voice-pause"]').exists()).toBe(true);
    wrapper.unmount();
  });

  it('pauses into a preview state with its own player', async () => {
    const { wrapper, plugin } = await mountRecorder();
    plugin.emit('record-progress', 7_200);

    await wrapper.find('[data-test="voice-pause"]').trigger('click');

    expect(plugin.pauseRecording).toHaveBeenCalledOnce();
    expect(wrapper.attributes('data-status')).toBe('paused');
    expect(wrapper.find('[data-test="voice-resume"]').exists()).toBe(true);
    expect(wrapper.find('[data-test="voice-preview-toggle"]').exists()).toBe(
      true
    );
    expect(wrapper.find('[data-test="voice-preview-timer"]').text()).toContain(
      '0:07'
    );
    // Preview uses a second WaveSurfer without the record plugin.
    expect(players).toHaveLength(1);
    expect(players[0].options.url).toBe('blob:preview');

    await wrapper.find('[data-test="voice-preview-toggle"]').trigger('click');
    expect(players[0].playPause).toHaveBeenCalledOnce();
    expect(plugin.stopRecording).not.toHaveBeenCalled();
    wrapper.unmount();
  });

  it('resumes the same recording and drops the preview player', async () => {
    const { wrapper, plugin } = await mountRecorder();
    await wrapper.find('[data-test="voice-pause"]').trigger('click');
    const previewPlayer = players[0];

    await wrapper.find('[data-test="voice-resume"]').trigger('click');

    expect(plugin.resumeRecording).toHaveBeenCalledOnce();
    expect(plugin.startRecording).toHaveBeenCalledOnce();
    expect(previewPlayer.destroy).toHaveBeenCalled();
    expect(wrapper.attributes('data-status')).toBe('recording');
    wrapper.unmount();
  });

  it('send button asks the composer to send', async () => {
    const { wrapper } = await mountRecorder();
    await wrapper.find('[data-test="voice-send"]').trigger('click');
    expect(wrapper.emitted('send')).toHaveLength(1);
    wrapper.unmount();
  });

  it('stops and returns the file while recording, emitting finishRecord once', async () => {
    const { wrapper, plugin } = await mountRecorder();

    const first = wrapper.vm.stopRecordingAndGetFile();
    const second = wrapper.vm.stopRecordingAndGetFile();
    expect(second).toBe(first);
    const file = await first;
    await flushPromises();

    expect(plugin.stopRecording).toHaveBeenCalledOnce();
    expect(file.type).toBe('audio/ogg');
    expect(file.name).toMatch(/\.ogg$/);
    expect(wrapper.emitted('finishRecord')).toHaveLength(1);
    expect(wrapper.attributes('data-status')).toBe('sending');
    expect(await wrapper.vm.stopRecordingAndGetFile()).toBeNull();
    expect(wrapper.emitted('finishRecord')).toHaveLength(1);
    wrapper.unmount();
  });

  it('stops and returns the file while paused', async () => {
    const { wrapper, plugin } = await mountRecorder();
    wrapper.vm.pauseRecording();
    await flushPromises();

    const file = await wrapper.vm.stopRecordingAndGetFile();
    await flushPromises();

    expect(plugin.stopRecording).toHaveBeenCalledOnce();
    expect(file.file).toBeInstanceOf(File);
    expect(wrapper.emitted('finishRecord')).toHaveLength(1);
    wrapper.unmount();
  });

  it('discard stops the mic and never emits a file', async () => {
    const { wrapper, plugin } = await mountRecorder();

    await wrapper.find('[data-test="voice-discard"]').trigger('click');
    await flushPromises();

    expect(wrapper.emitted('discard')).toHaveLength(1);
    expect(plugin.stopMic).toHaveBeenCalled();
    expect(plugin.micOn).toBe(false);
    expect(wrapper.emitted('finishRecord')).toBeUndefined();
    wrapper.unmount();
  });

  it('Esc discards and Enter sends', async () => {
    const { wrapper } = await mountRecorder();

    document.body.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'Enter', bubbles: true })
    );
    expect(wrapper.emitted('send')).toHaveLength(1);

    document.body.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })
    );
    expect(wrapper.emitted('discard')).toHaveLength(1);
    wrapper.unmount();
  });

  it('unmount releases the microphone without emitting a file', async () => {
    const { wrapper, plugin } = await mountRecorder();
    wrapper.vm.pauseRecording();
    await flushPromises();

    wrapper.unmount();
    await flushPromises();

    expect(plugin.stopMic).toHaveBeenCalled();
    expect(plugin.micOn).toBe(false);
    expect(wrapper.emitted('finishRecord')).toBeUndefined();
  });

  it('reports a denied microphone', async () => {
    micState.deny = true;
    const { wrapper } = await mountRecorder();

    const [[payload]] = wrapper.emitted('recordError');
    expect(payload.error.name).toBe('NotAllowedError');
    wrapper.unmount();
  });

  it('leaves Enter/Esc alone when focus is in another field or dialog', async () => {
    const { wrapper } = await mountRecorder();
    const input = document.createElement('input');
    document.body.appendChild(input);
    const outsideListener = vi.fn();
    document.addEventListener('keydown', outsideListener);

    input.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'Enter', bubbles: true })
    );
    input.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })
    );

    expect(wrapper.emitted('send')).toBeUndefined();
    expect(wrapper.emitted('discard')).toBeUndefined();
    expect(outsideListener).toHaveBeenCalledTimes(2);
    document.removeEventListener('keydown', outsideListener);
    input.remove();
    wrapper.unmount();
  });

  it('handles Esc when focus is on the bar itself', async () => {
    const { wrapper } = await mountRecorder();
    expect(document.activeElement).toBe(wrapper.element);
    wrapper.element.dispatchEvent(
      new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })
    );
    expect(wrapper.emitted('discard')).toHaveLength(1);
    wrapper.unmount();
  });

  it('can be discarded after a send got stuck, but not while the composer is busy', async () => {
    const { wrapper } = await mountRecorder({ isBusy: true });
    await wrapper.vm.stopRecordingAndGetFile();
    await flushPromises();
    expect(wrapper.attributes('data-status')).toBe('sending');

    await wrapper.find('[data-test="voice-discard"]').trigger('click');
    expect(wrapper.emitted('discard')).toBeUndefined();

    await wrapper.setProps({ isBusy: false });
    await wrapper.find('[data-test="voice-discard"]').trigger('click');
    expect(wrapper.emitted('discard')).toHaveLength(1);
    wrapper.unmount();
  });

  it('keeps the converted file for a retry after a failed send', async () => {
    const { wrapper } = await mountRecorder();
    const file = await wrapper.vm.stopRecordingAndGetFile();
    await flushPromises();

    wrapper.vm.showSendFailed();
    await wrapper.vm.$nextTick();
    expect(wrapper.attributes('data-status')).toBe('stopped');
    expect(
      wrapper.find('[data-test="voice-send"]').attributes()
    ).not.toHaveProperty('disabled');
    expect(wrapper.vm.getRecordedFile()).toBe(file);

    wrapper.vm.markSending();
    await wrapper.vm.$nextTick();
    expect(wrapper.attributes('data-status')).toBe('sending');
    expect(wrapper.emitted('finishRecord')).toHaveLength(1);
    wrapper.unmount();
  });
});
