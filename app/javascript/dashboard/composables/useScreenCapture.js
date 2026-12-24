import { computed, onBeforeUnmount, ref } from 'vue';

// A photo or a short video of the screen, from the browser itself. Phones do not
// have it: there the person attaches the screenshot.
const VIDEO_LIMIT = 240;
const VIDEO_BITS = 1200000;
const pause = ms =>
  new Promise(resolve => {
    setTimeout(resolve, ms);
  });
const stamp = () =>
  new Date().toLocaleTimeString('pt-BR').replace(/:/g, '-').slice(0, 8);

export const useScreenCapture = ({ hide, show, onFile }) => {
  const available = Boolean(navigator.mediaDevices?.getDisplayMedia);
  const seconds = ref(-1);
  const recording = computed(() => seconds.value >= 0);
  let recorder = null;
  let timer = null;

  // null when the person gives up on the question of the browser.
  const ask = async () => {
    try {
      return await navigator.mediaDevices.getDisplayMedia({
        video: { frameRate: 12 },
        audio: false,
        preferCurrentTab: true,
        selfBrowserSurface: 'include',
      });
    } catch {
      return null;
    }
  };
  const release = stream => stream.getTracks().forEach(track => track.stop());

  const photo = async () => {
    const stream = await ask();
    if (!stream) return;
    try {
      hide();
      const video = document.createElement('video');
      video.muted = true;
      video.srcObject = stream;
      await video.play();
      // The bar of the browser and this window leave the picture first.
      await pause(700);
      const canvas = document.createElement('canvas');
      canvas.width = video.videoWidth;
      canvas.height = video.videoHeight;
      canvas.getContext('2d').drawImage(video, 0, 0);
      const blob = await new Promise(resolve => {
        canvas.toBlob(resolve, 'image/jpeg', 0.9);
      });
      if (blob)
        onFile(new File([blob], `Tela ${stamp()}.jpg`, { type: 'image/jpeg' }));
    } finally {
      release(stream);
      show();
    }
  };

  const stop = () => {
    if (recorder?.state === 'recording') recorder.stop();
  };
  const record = async () => {
    const stream = await ask();
    if (!stream) return;
    const chunks = [];
    recorder = new MediaRecorder(stream, { videoBitsPerSecond: VIDEO_BITS });
    recorder.ondataavailable = ({ data }) => data.size && chunks.push(data);
    recorder.onstop = () => {
      clearInterval(timer);
      seconds.value = -1;
      release(stream);
      const type = recorder.mimeType.split(';')[0] || 'video/webm';
      const name = `Vídeo ${stamp()}.${type.endsWith('mp4') ? 'mp4' : 'webm'}`;
      if (chunks.length) onFile(new File(chunks, name, { type }));
      show();
    };
    // "Parar de compartilhar", on the bar of the browser.
    stream.getVideoTracks()[0].addEventListener('ended', stop);
    recorder.start(1000);
    seconds.value = 0;
    timer = setInterval(() => {
      seconds.value += 1;
      if (seconds.value >= VIDEO_LIMIT) stop();
    }, 1000);
    hide();
  };

  onBeforeUnmount(() => {
    clearInterval(timer);
    stop();
  });

  return { available, photo, record, recording, seconds, stop };
};
