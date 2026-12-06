import { computePeaks, resamplePeaks } from './audioWaveform.js';

describe('voice note waveform', () => {
  it('rises where the recording is loud and drops in the pauses', () => {
    const samples = new Float32Array(4000);
    // Silence, speech, silence, louder speech.
    for (let i = 1000; i < 2000; i += 1) samples[i] = Math.sin(i) * 0.3;
    for (let i = 3000; i < 4000; i += 1) samples[i] = Math.sin(i) * 0.9;

    const peaks = computePeaks([samples], 4);

    expect(peaks[0]).toBeLessThan(0.1);
    expect(peaks[2]).toBeLessThan(0.1);
    expect(peaks[1]).toBeGreaterThan(0.3);
    expect(peaks[1]).toBeLessThan(peaks[3]);
    expect(peaks[3]).toBe(1);
  });

  it('fits the peaks to the number of bars that fit the bubble', () => {
    const peaks = [0.1, 0.9, 0.2, 0.3, 0.8, 0.1];

    expect(resamplePeaks(peaks, 3)).toEqual([0.9, 0.3, 0.8]);
    expect(resamplePeaks(peaks, 12)).toHaveLength(12);
    expect(resamplePeaks([], 5)).toEqual([]);
  });
});
