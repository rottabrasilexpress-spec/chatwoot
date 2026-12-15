import { defineComponent, ref } from 'vue';
import { flushPromises, mount } from '@vue/test-utils';
import AudioChip from './Audio.vue';
import { provideMessageContext } from '../provider.js';
import { MESSAGE_TYPES } from '../constants.js';

vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ref([]),
}));

const { createTranscription } = vi.hoisted(() => ({
  createTranscription: vi.fn(),
}));
vi.mock('dashboard/api/inbox/audioTranscription', () => ({
  default: { create: createTranscription },
}));

const mountAudio = (
  dataUrl = 'https://example.com/audio.ogg',
  extraAttachment = {}
) => {
  const Host = defineComponent({
    components: { AudioChip },
    setup() {
      provideMessageContext({
        messageType: ref(MESSAGE_TYPES.INCOMING),
        conversationId: ref(42),
        sender: ref({ name: 'Leo', thumbnail: '' }),
      });
    },
    data: () => ({
      attachment: {
        dataUrl,
        fileType: 'audio',
        ...extraAttachment,
      },
    }),
    template: '<AudioChip :attachment="attachment" />',
  });

  return mount(Host, {
    global: { stubs: { Icon: true, Avatar: true }, mocks: { $t: key => key } },
  });
};

describe('message audio chip', () => {
  it('plays files from this installation through the current dashboard origin', () => {
    vi.stubGlobal('chatwootConfig', { hostURL: 'https://media.example' });
    try {
      const path = '/rails/active_storage/blobs/redirect/signed/voice.ogg';
      const player = mountAudio(
        `https://media.example${path}?disposition=inline`
      ).get('audio').element;
      expect(new URL(player.src).origin).toBe(window.location.origin);
      expect(new URL(player.src).pathname).toBe(path);
      expect(new URL(player.src).searchParams.get('disposition')).toBe(
        'inline'
      );
    } finally {
      vi.unstubAllGlobals();
    }
  });

  it('reloads a failed media connection on the next play without refreshing the chat', async () => {
    const wrapper = mountAudio();
    const audio = wrapper.get('audio').element;
    let networkError = { code: 2 };
    Object.defineProperty(audio, 'error', { get: () => networkError });
    audio.load = vi.fn(() => {
      networkError = null;
    });
    audio.play = vi.fn(async () => {
      if (networkError)
        throw new DOMException('Network error', 'NotSupportedError');
    });

    await wrapper.get('audio').trigger('error');
    await wrapper.get('.rotta-audio__play').trigger('click');

    expect(audio.load).toHaveBeenCalledOnce();
    expect(wrapper.get('.rotta-audio__play').attributes('aria-label')).toBe(
      'Pausar áudio'
    );
  });

  it('shows the photo at rest and the speed pill while playing', async () => {
    const wrapper = mountAudio();
    const audio = wrapper.get('audio').element;
    audio.play = vi.fn().mockResolvedValue();

    expect(wrapper.find('[data-test="audio-speed"]').exists()).toBe(false);
    expect(wrapper.find('.rotta-audio__duration').text()).toBe('0:00');

    await wrapper.get('.rotta-audio__play').trigger('click');
    await flushPromises();
    const speedButton = wrapper.get('[data-test="audio-speed"]');
    expect(speedButton.text()).toBe('1x');

    await speedButton.trigger('click');

    expect(speedButton.text()).toBe('1.5x');
  });

  it('keeps the player stopped when browser playback is rejected', async () => {
    const wrapper = mountAudio();
    const audio = wrapper.get('audio').element;
    audio.play = vi.fn().mockRejectedValue(new Error('media unavailable'));

    await wrapper.get('.rotta-audio__play').trigger('click');
    await Promise.resolve();

    expect(audio.play).toHaveBeenCalledOnce();
    expect(wrapper.get('.rotta-audio__play').attributes('aria-label')).toBe(
      'Reproduzir áudio'
    );
  });

  it('shows the pause state only after browser playback starts', async () => {
    const wrapper = mountAudio();
    const audio = wrapper.get('audio').element;
    audio.play = vi.fn().mockResolvedValue(undefined);

    await wrapper.get('.rotta-audio__play').trigger('click');

    expect(wrapper.get('.rotta-audio__play').attributes('aria-label')).toBe(
      'Pausar áudio'
    );
  });

  it('transcribes the audio on demand and shows the text in the bubble', async () => {
    createTranscription.mockResolvedValue({ data: { text: ' Bom dia ' } });
    vi.stubGlobal(
      'fetch',
      vi.fn().mockResolvedValue({
        ok: true,
        blob: async () => new Blob(['x'], { type: 'audio/ogg' }),
      })
    );
    try {
      const wrapper = mountAudio('https://example.com/a.ogg', { id: 901 });
      await wrapper.get('[data-test="audio-transcribe"]').trigger('click');
      await vi.waitFor(() =>
        expect(wrapper.find('.rotta-audio__transcript').exists()).toBe(true)
      );

      const [{ conversationId, file }] = createTranscription.mock.calls[0];
      expect(conversationId).toBe(42);
      expect(file.type).toBe('audio/ogg');
      expect(wrapper.get('.rotta-audio__transcript').text()).toBe('Bom dia');
      expect(wrapper.find('[data-test="audio-transcribe"]').exists()).toBe(
        false
      );
    } finally {
      vi.unstubAllGlobals();
    }
  });

  it('explains why a transcription failed', async () => {
    createTranscription.mockRejectedValue({ response: { status: 403 } });
    vi.stubGlobal(
      'fetch',
      vi.fn().mockResolvedValue({
        ok: true,
        blob: async () => new Blob(['x'], { type: 'audio/ogg' }),
      })
    );
    try {
      const wrapper = mountAudio('https://example.com/b.ogg', { id: 902 });
      await wrapper.get('[data-test="audio-transcribe"]').trigger('click');
      await vi.waitFor(() =>
        expect(wrapper.find('[role="alert"]').exists()).toBe(true)
      );
      expect(wrapper.get('[role="alert"]').text()).toBe(
        'Transcrição indisponível: nenhuma chave de transcrição está configurada no servidor.'
      );
    } finally {
      vi.unstubAllGlobals();
    }
  });

  it('seeks 5 seconds with the arrow keys and toggles with space', async () => {
    const wrapper = mountAudio('https://example.com/keys.ogg', { id: 901 });
    const audio = wrapper.get('audio').element;
    Object.defineProperty(audio, 'duration', { value: 60 });
    audio.play = vi.fn(async () => {});
    await wrapper.get('audio').trigger('loadedmetadata');

    const waveform = wrapper.get('[role="slider"]');
    await waveform.trigger('keydown', { key: 'ArrowRight' });
    expect(audio.currentTime).toBe(5);
    await waveform.trigger('keydown', { key: 'ArrowLeft' });
    await waveform.trigger('keydown', { key: 'ArrowLeft' });
    expect(audio.currentTime).toBe(0);

    await waveform.trigger('keydown', { key: ' ' });
    expect(audio.play).toHaveBeenCalledOnce();
  });

  it('marks an unplayed voice note until it is played', async () => {
    window.localStorage.removeItem('rotta:played-voice-notes');
    const wrapper = mountAudio('https://example.com/new.ogg', { id: 902 });
    const audio = wrapper.get('audio').element;
    audio.play = vi.fn(async () => {});

    expect(wrapper.find('.rotta-audio--unplayed').exists()).toBe(true);
    expect(wrapper.find('.rotta-audio__new').exists()).toBe(true);

    await wrapper.get('.rotta-audio__play').trigger('click');
    await flushPromises();

    expect(wrapper.find('.rotta-audio--unplayed').exists()).toBe(false);
    expect(
      JSON.parse(window.localStorage.getItem('rotta:played-voice-notes'))
    ).toContain('902');
  });
});
