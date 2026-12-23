// Writes app/javascript/dashboard/assets/css/rotta-themes.css from the
// colour kit (helper/rottaThemes.js): node script/rotta_themes.mjs
// and helper/rottaThemeBase.js from the default colours in _rotta-macos.scss.
// The colours themselves are worked out in helper/rottaThemeTokens.js.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const dash = path.join(repo, 'app/javascript/dashboard');
const load = file => import(pathToFileURL(path.join(dash, file)).href);
const { ROTTA_THEMES, DEFAULT_THEME } = await load('helper/rottaThemes.js');
const { RETINTED, legibility, themeRules } = await load(
  'helper/rottaThemeTokens.js'
);
const target = path.join(dash, 'assets/css/rotta-themes.css');
const baseTarget = path.join(dash, 'helper/rottaThemeBase.js');

// ---------- default tokens ----------
export const readBase = () => {
  const blocks = fs
    .readFileSync(path.join(dash, 'assets/scss/_rotta-macos.scss'), 'utf8')
    .split('\n.dark {');
  const names = [...RETINTED];
  for (let i = 1; i <= 12; i += 1) names.push(`slate-${i}`, `blue-${i}`);
  const read = block =>
    Object.fromEntries(
      names.map(name => {
        const found = block.match(
          new RegExp(`--${name}: (\\d+),? (\\d+),? (\\d+)`)
        );
        return [name, found.slice(1, 4).map(Number)];
      })
    );
  return { light: read(blocks[0]), dark: read(blocks[1]) };
};
const base = readBase();

// ---------- report ----------
export const report = () =>
  ROTTA_THEMES.filter(t => t.id !== DEFAULT_THEME).flatMap(theme =>
    ['light', 'dark'].map(mode => ({
      id: theme.id,
      mode,
      ...legibility(theme, mode, base),
    }))
  );

export const render = () => {
  const lines = [
    '/* Written by script/rotta_themes.mjs from helper/rottaThemes.js.',
    '   Do not edit by hand: change the kit and run the script again.',
    '',
    '   The default colours have no block here, so they stay as they are in',
    '   _rotta-macos.scss. */',
  ];
  ROTTA_THEMES.filter(theme => theme.id !== DEFAULT_THEME).forEach(theme =>
    lines.push(...themeRules(theme, base))
  );
  lines.push(
    '',
    '/* ---------- One accent in the composer ---------- */',
    '/* The default keeps its blue "Responder" and green microphone. */',
    ":root[data-rotta-theme] #app .rotta-mode-tab--reply[data-active='true'] {",
    '  color: rgb(var(--blue-11));',
    '}',
    '',
    ':root[data-rotta-theme] #app .reply-box {',
    '  --teal-9: var(--blue-9);',
    '  --teal-10: var(--blue-10);',
    '}'
  );
  return `${lines.join('\n')}\n`;
};

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  fs.writeFileSync(target, render());
  fs.writeFileSync(
    baseTarget,
    [
      '// Written by script/rotta_themes.mjs from _rotta-macos.scss. Do not edit.',
      `export const THEME_BASE = ${JSON.stringify(base)};`,
      '',
    ].join('\n')
  );
  report().forEach(({ id, mode, ...rest }) => {
    const low = Object.entries(rest).filter(
      ([name, value]) =>
        value < (name === 'hora/lista' && mode === 'dark' ? 3.5 : 4.5)
    );
    // eslint-disable-next-line no-console
    console.log(
      id.padEnd(7),
      mode.padEnd(5),
      Object.values(rest)
        .map(v => v.toFixed(1))
        .join(' '),
      low.length ? `<- ${low.map(([n, v]) => `${n} ${v.toFixed(2)}`)}` : 'ok'
    );
  });
}
