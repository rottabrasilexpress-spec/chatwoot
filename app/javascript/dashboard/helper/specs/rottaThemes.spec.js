import fs from 'node:fs';
import path from 'node:path';
import { render, report } from '../../../../../script/rotta_themes.mjs';

const stylesheet = path.resolve(__dirname, '../../assets/css/rotta-themes.css');

describe('Rotta colour kit', () => {
  it('has the stylesheet up to date with the kit', () => {
    expect(fs.readFileSync(stylesheet, 'utf8').replace(/\r/g, '')).toBe(
      render()
    );
  });

  it('keeps every text readable, in light and dark', () => {
    report().forEach(({ id, mode, ...pairs }) => {
      Object.entries(pairs).forEach(([pair, contrast]) => {
        const quiet = mode === 'dark' && pair === 'hora/lista';
        expect(contrast, `${id} ${mode} ${pair}`).toBeGreaterThanOrEqual(
          quiet ? 3.5 : 4.5
        );
      });
    });
  });
});
