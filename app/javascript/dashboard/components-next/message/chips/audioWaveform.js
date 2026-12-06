// Real waveforms for voice notes: the loudness of the recording itself, so
// the bars rise where the person speaks and drop in the pauses, as on
// WhatsApp. Computed once per file in the browser and kept for the session.

export const PEAK_COUNT = 120;
// Larger files are not decoded (memory on phones); they keep a neutral shape.
const MAX_DECODE_BYTES = 6 * 1024 * 1024;
const MAX_PARALLEL = 2;
const MIN_LEVEL = 0.08;

const peaksCache = new Map();
const pending = new Map();
const queue = [];
let running = 0;
let decoder = null;

const getDecoder = () => {
  if (decoder) return decoder;
  const Offline =
    window.OfflineAudioContext || window.webkitOfflineAudioContext;
  if (!Offline) return null;
  // An offline context decodes without a user gesture and plays nothing.
  decoder = new Offline(1, 1, 44100);
  return decoder;
};

const decode = (context, buffer) =>
  new Promise((resolve, reject) => {
    // Old Safari only has the callback form.
    const result = context.decodeAudioData(buffer, resolve, reject);
    if (result && typeof result.then === 'function') {
      result.then(resolve, reject);
    }
  });

// Loudness (RMS) per slice of the recording, scaled to 0–1.
export const computePeaks = (channels, count = PEAK_COUNT) => {
  const length = channels[0]?.length || 0;
  if (!length) return [];
  const size = length / count;
  const levels = [];
  for (let i = 0; i < count; i += 1) {
    const start = Math.floor(i * size);
    const end = Math.max(start + 1, Math.floor((i + 1) * size));
    const step = Math.max(1, Math.floor((end - start) / 400));
    let sum = 0;
    let samples = 0;
    for (let s = start; s < end; s += step) {
      let value = 0;
      channels.forEach(channel => {
        value += Math.abs(channel[s] || 0);
      });
      value /= channels.length;
      sum += value * value;
      samples += 1;
    }
    levels.push(Math.sqrt(sum / samples));
  }
  const sorted = [...levels].sort((a, b) => a - b);
  const loudest = sorted[sorted.length - 1];
  // The background noise (quietest 5%) is the floor, so pauses drop to the
  // baseline and continuous speech still shows its rises and falls.
  const floor = sorted[Math.floor(sorted.length * 0.05)];
  const range = loudest - floor;
  if (!range) return levels.map(() => (loudest ? 0.5 : MIN_LEVEL));
  return levels.map(level => {
    const ratio = Math.max(0, (level - floor) / range);
    return MIN_LEVEL + (1 - MIN_LEVEL) * ratio;
  });
};

// Fits the stored peaks to the number of bars that fit the bubble.
export const resamplePeaks = (peaks, count) => {
  if (!peaks?.length || count <= 0) return [];
  return Array.from({ length: count }, (_, i) => {
    const start = Math.floor((i * peaks.length) / count);
    const end = Math.max(
      start + 1,
      Math.floor(((i + 1) * peaks.length) / count)
    );
    let top = 0;
    for (let p = start; p < end && p < peaks.length; p += 1) {
      top = Math.max(top, peaks[p]);
    }
    return top;
  });
};

const load = async url => {
  const context = getDecoder();
  if (!context) throw new Error('decoder_unavailable');
  const response = await fetch(url, { credentials: 'same-origin' });
  if (!response.ok) throw new Error('audio_unavailable');
  const length = Number(response.headers.get('content-length'));
  if (length > MAX_DECODE_BYTES) throw new Error('audio_too_large');
  const buffer = await response.arrayBuffer();
  if (buffer.byteLength > MAX_DECODE_BYTES) throw new Error('audio_too_large');
  const audio = await decode(context, buffer);
  const channels = [];
  for (let c = 0; c < audio.numberOfChannels; c += 1) {
    channels.push(audio.getChannelData(c));
  }
  return computePeaks(channels);
};

let next = () => {};

const finishJob = () => {
  running -= 1;
  next();
};

const startJob = job => {
  running += 1;
  load(job.url).then(job.resolve, job.reject).finally(finishJob);
};

next = () => {
  while (running < MAX_PARALLEL && queue.length) startJob(queue.shift());
};

export const cachedPeaks = key => peaksCache.get(key) || null;

// Resolves with the peaks, or null when the file cannot be read here.
export const loadPeaks = (key, url) => {
  if (peaksCache.has(key)) return Promise.resolve(peaksCache.get(key));
  if (pending.has(key)) return pending.get(key);
  const promise = new Promise((resolve, reject) => {
    queue.push({ url, resolve, reject });
    next();
  })
    .then(peaks => {
      const value = peaks.length ? peaks : null;
      peaksCache.set(key, value);
      return value;
    })
    .catch(() => {
      peaksCache.set(key, null);
      return null;
    })
    .finally(() => pending.delete(key));
  pending.set(key, promise);
  return promise;
};
