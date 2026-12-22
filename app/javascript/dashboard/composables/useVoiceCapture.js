import { computed, onBeforeUnmount, ref, shallowRef } from 'vue';

const MIME_TYPES = ['audio/webm;codecs=opus', 'audio/webm', 'audio/mp4'];
const BARS = 48;
const TICK = 60;
const SHORTEST = 0.6;

// Records a question by voice, WhatsApp style: live level, pause, discard.
export function useVoiceCapture() {
  const state = ref('idle');
  const seconds = ref(0);
  const levels = shallowRef([]);
  let stream = null;
  let recorder = null;
  let context = null;
  let analyser = null;
  let timer = null;
  let chunks = [];
  let session = 0;

  const release = () => {
    window.clearInterval(timer);
    timer = null;
    stream?.getTracks().forEach(track => track.stop());
    stream = null;
    if (context && context.state !== 'closed') context.close().catch(() => {});
    context = null;
    analyser = null;
  };
  const reset = () => {
    session += 1;
    release();
    recorder = null;
    chunks = [];
    state.value = 'idle';
    seconds.value = 0;
    levels.value = [];
  };

  const listen = () => {
    const Context = window.AudioContext || window.webkitAudioContext;
    if (!Context) return;
    context = new Context();
    analyser = context.createAnalyser();
    analyser.fftSize = 512;
    context.createMediaStreamSource(stream).connect(analyser);
  };
  const level = () => {
    if (!analyser) return 0;
    const samples = new Uint8Array(analyser.fftSize);
    analyser.getByteTimeDomainData(samples);
    let sum = 0;
    samples.forEach(value => {
      sum += ((value - 128) / 128) ** 2;
    });
    return Math.min(1, Math.sqrt(sum / samples.length) * 4.5);
  };
  const tick = () => {
    if (state.value !== 'recording') return;
    seconds.value += TICK / 1000;
    levels.value = [...levels.value, level()].slice(-BARS);
  };

  const start = async () => {
    if (state.value !== 'idle') return;
    session += 1;
    const mine = session;
    state.value = 'asking';
    try {
      const opened = await navigator.mediaDevices.getUserMedia({
        audio: { echoCancellation: true, noiseSuppression: true },
      });
      if (mine !== session) {
        opened.getTracks().forEach(track => track.stop());
        return;
      }
      stream = opened;
      const mimeType = MIME_TYPES.find(type =>
        MediaRecorder.isTypeSupported?.(type)
      );
      recorder = new MediaRecorder(stream, mimeType ? { mimeType } : undefined);
      recorder.ondataavailable = event => {
        if (event.data.size) chunks.push(event.data);
      };
      listen();
      recorder.start(250);
      state.value = 'recording';
      timer = window.setInterval(tick, TICK);
    } catch (error) {
      if (mine === session) reset();
      throw error;
    }
  };

  const pause = () => {
    if (state.value !== 'recording') return;
    recorder.pause();
    state.value = 'paused';
  };
  const resume = () => {
    if (state.value !== 'paused') return;
    recorder.resume();
    state.value = 'recording';
  };

  // Resolves with the file, or null when nothing was said.
  const finish = () =>
    new Promise(resolve => {
      if (!recorder || !['recording', 'paused'].includes(state.value)) {
        resolve(null);
        return;
      }
      const type = (recorder.mimeType || 'audio/webm').split(';')[0];
      const duration = seconds.value;
      recorder.onstop = () => {
        const blob = new Blob(chunks, { type });
        reset();
        resolve(
          duration < SHORTEST || !blob.size
            ? null
            : {
                seconds: Math.max(1, Math.round(duration)),
                file: new File(
                  [blob],
                  `pergunta.${type.endsWith('mp4') ? 'mp4' : 'webm'}`,
                  { type }
                ),
              }
        );
      };
      recorder.stop();
    });

  onBeforeUnmount(reset);

  return {
    active: computed(() => state.value !== 'idle'),
    discard: reset,
    finish,
    levels,
    pause,
    resume,
    seconds,
    start,
    state,
  };
}
