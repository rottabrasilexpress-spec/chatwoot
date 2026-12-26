import {
  CUSTOM_FIELDS,
  CUSTOM_STARTS,
  cleanColors,
  customTheme,
  startFrom,
} from '../rottaCustomTheme';
import { colorChart, freeOption } from '../rottaFreeColor';
import { ROTTA_THEMES } from '../rottaThemes';
import { THEME_BASE } from '../rottaThemeBase';
import { hex, legibility, lum, themeRules, toLch } from '../rottaThemeTokens';
import { readBase } from '../../../../../script/rotta_themes.mjs';

const MODES = ['light', 'dark'];

const distance = (a, b) => {
  const [p, q] = [a, b].map(color => {
    const { l, c, h } = toLch(hex(color));
    return [l * 100, c * Math.cos(h) * 100, c * Math.sin(h) * 100];
  });
  return Math.hypot(...p.map((value, i) => value - q[i]));
};

// Every pair of options from two different parts, over each starting point.
const mixes = () => {
  const out = new Map();
  Object.values(CUSTOM_STARTS).forEach(start => {
    CUSTOM_FIELDS.forEach((a, i) =>
      CUSTOM_FIELDS.slice(i + 1).forEach(b =>
        a.options.forEach(x =>
          b.options.forEach(y => {
            const picks = { ...start, [a.id]: x.id, [b.id]: y.id };
            out.set(Object.values(picks).join(), picks);
          })
        )
      )
    );
  });
  return [...out.values()];
};

describe('Rotta custom colours', () => {
  it('uses the default tokens as they are in the stylesheet', () => {
    expect(THEME_BASE).toEqual(readBase());
  });

  it('keeps every text readable in every mix, in light and dark', () => {
    const low = new Set();
    mixes().forEach(picks => {
      const theme = customTheme(picks);
      MODES.forEach(mode =>
        Object.entries(legibility(theme, mode, THEME_BASE)).forEach(
          ([pair, value]) => {
            const quiet = mode === 'dark' && pair === 'hora/lista';
            if (value < (quiet ? 3.5 : 4.5))
              low.add(
                `${mode} ${pair} ${value.toFixed(2)} ${JSON.stringify(picks)}`
              );
          }
        )
      );
    });
    expect([...low]).toEqual([]);
  });

  // Every tone of the wide charts and the extremes of the free picker.
  it('keeps every text readable with any colour in any part', () => {
    const wild = ['#ff0000', '#00ff00', '#0000ff', '#ffff00', '#ff00ff'];
    wild.push('#00ffff', '#000000', '#ffffff', '#808080', '#7a4b12', '#c86b98');
    const low = new Set();
    Object.values(CUSTOM_STARTS).forEach(start =>
      CUSTOM_FIELDS.forEach(({ id }) => {
        const tones = colorChart(id)
          .flat()
          .map(({ color }) => color);
        [...tones, ...wild].forEach(color => {
          const theme = customTheme({ ...start, [id]: color });
          themeRules(theme, THEME_BASE);
          MODES.forEach(mode =>
            Object.entries(legibility(theme, mode, THEME_BASE)).forEach(
              ([pair, value]) => {
                const quiet = mode === 'dark' && pair === 'hora/lista';
                if (value < (quiet ? 3.4 : 4.4))
                  low.add(`${mode} ${id} ${color} ${pair} ${value.toFixed(2)}`);
              }
            )
          );
        });
      })
    );
    expect([...low]).toEqual([]);
  });

  it('keeps the picked colour as it is when the text reads on it', () => {
    CUSTOM_FIELDS.forEach(({ id }) =>
      colorChart(id)
        .flat()
        .slice(0, 48)
        .forEach(({ color }) =>
          expect(freeOption(id, color).light, `${id} ${color}`).toBe(color)
        )
    );
  });

  it('never lets a bubble sink into the background or the other bubble', () => {
    const {
      out,
      in: client,
      canvas,
    } = Object.fromEntries(
      CUSTOM_FIELDS.map(field => [field.id, field.options])
    );
    MODES.forEach(mode => {
      out.forEach(sent => {
        canvas.forEach(back =>
          expect(
            distance(sent[mode], back[mode]),
            `${mode} ${sent.id} ${back.id}`
          ).toBeGreaterThan(3.5)
        );
        client.forEach(received =>
          expect(
            distance(sent[mode], received[mode]),
            `${mode} ${sent.id} ${received.id}`
          ).toBeGreaterThan(5)
        );
      });
    });
  });

  it('keeps the options of a part apart from each other', () => {
    CUSTOM_FIELDS.forEach(({ id, options }) =>
      options.forEach((a, i) =>
        options
          .slice(i + 1)
          .forEach(b =>
            MODES.forEach(mode =>
              expect(
                distance(a[mode], b[mode]),
                `${id} ${mode} ${a.id} ${b.id}`
              ).toBeGreaterThan(1)
            )
          )
      )
    );
  });

  it('writes the stylesheet of every menu colour, dark ones included', () => {
    CUSTOM_FIELDS[0].options.forEach(option => {
      const theme = customTheme({ side: option.id });
      const rules = themeRules(theme, THEME_BASE).join('\n');
      expect(theme.darkSidebar).toBe(lum(hex(option.light)) < 0.2);
      expect(rules).toContain(":root[data-rotta-theme='personalizada'] {");
      expect(rules).toContain(
        `--rotta-side-bg: ${option.light.toLowerCase()};`
      );
    });
  });

  it('starts from the ready combinations and repairs unknown picks', () => {
    ROTTA_THEMES.forEach(({ id }) =>
      expect(cleanColors(CUSTOM_STARTS[id])).toEqual(CUSTOM_STARTS[id])
    );
    expect(startFrom('inexistente')).toEqual(CUSTOM_STARTS.atual);
    expect(cleanColors(null)).toEqual(CUSTOM_STARTS.atual);
    expect(
      cleanColors({ side: 'mata', list: 'neon', out: '#A1B2C3', extra: 'x' })
    ).toEqual({ ...CUSTOM_STARTS.atual, side: 'mata', out: '#A1B2C3' });
  });
});
