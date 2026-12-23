// Writes app/javascript/dashboard/assets/css/rotta-themes.css from the
// colour kit (helper/rottaThemes.js): node script/rotta_themes.mjs
//
// Each theme only overrides tokens. The greys and the accent scale keep the
// lightness steps of _rotta-macos.scss and take the hue of the theme, so text,
// borders and hovers stay as readable as they are in the default colours.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const dash = path.join(repo, 'app/javascript/dashboard');
const { ROTTA_THEMES, DEFAULT_THEME } = await import(
  pathToFileURL(path.join(dash, 'helper/rottaThemes.js')).href
);
const base = fs.readFileSync(
  path.join(dash, 'assets/scss/_rotta-macos.scss'),
  'utf8'
);
const target = path.join(dash, 'assets/css/rotta-themes.css');

// ---------- colour maths (sRGB <-> OKLCH) ----------
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const lin = c => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
const gam = c => (c <= 0.0031308 ? c * 12.92 : 1.055 * c ** (1 / 2.4) - 0.055);
const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
const toLch = rgb => {
  const [r, g, b] = rgb.map(v => lin(v / 255));
  const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459945 * b);
  const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  const A = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s;
  const B = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s;
  return {
    l: 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
    c: Math.hypot(A, B),
    h: Math.atan2(B, A),
  };
};
const toRgb = ({ l: L, c, h }) => {
  const a = c * Math.cos(h);
  const b = c * Math.sin(h);
  const l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3;
  const m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3;
  const s = (L - 0.0894841775 * a - 1.291485548 * b) ** 3;
  return [
    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s,
  ].map(v => Math.round(clamp(gam(clamp(v))) * 255));
};
const lum = rgb => {
  const [r, g, b] = rgb.map(v => lin(v / 255));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};
const contrast = (a, b) => {
  const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p);
  return (x + 0.05) / (y + 0.05);
};
const mix = (a, b, t) => a.map((v, i) => Math.round(v * t + b[i] * (1 - t)));
const shift = (rgb, dl) => {
  const c = toLch(rgb);
  return toRgb({ ...c, l: clamp(c.l + dl) });
};
// Walks the lightness until the colour reads on every background given.
const readable = (rgb, backgrounds, min, step) => {
  const reads = color => backgrounds.every(b => contrast(color, b) >= min);
  let out = rgb;
  for (let i = 0; i < 60 && !reads(out); i += 1) out = shift(out, step);
  return out;
};
const triple = rgb => rgb.join(' ');
const rgba = (rgb, a) => `rgba(${rgb.join(', ')}, ${a})`;
const css = rgb => `#${rgb.map(v => v.toString(16).padStart(2, '0')).join('')}`;

// ---------- default tokens ----------
const [lightBlock, darkBlock] = base.split('\n.dark {');
const read = (block, name) => {
  const found = block.match(new RegExp(`--${name}: (\\d+),? (\\d+),? (\\d+)`));
  return found.slice(1, 4).map(Number);
};
const RETINTED = [
  'background-color',
  'surface-1',
  'surface-2',
  'surface-active',
  'solid-1',
  'solid-2',
  'solid-3',
  'solid-active',
  'card-color',
  'border-weak',
  'border-strong',
  'label-background',
];

// ---------- one theme, one mode ----------
export const tokens = (theme, mode) => {
  const dark = mode === 'dark';
  const block = dark ? darkBlock : lightBlock;
  const p = Object.fromEntries(
    Object.entries(theme[mode]).map(([k, v]) => [k, hex(v)])
  );
  const out = {};

  // Greys: same lightness steps, hue of the top bar.
  const tint = toLch(p.bar);
  const greyChroma = clamp(tint.c / (dark ? 0.012 : 0.02), 0.45, 1.15);
  const retint = rgb => {
    const c = toLch(rgb);
    return toRgb({ l: c.l, c: c.c * greyChroma, h: tint.h });
  };
  for (let i = 1; i <= 12; i += 1)
    out[`slate-${i}`] = retint(read(block, `slate-${i}`));
  out['slate-11'] = readable(
    out['slate-11'],
    [p.list, p.canvas, p.bar, p.field, p.out],
    4.5,
    dark ? 0.01 : -0.01
  );
  out['slate-10'] = readable(
    out['slate-10'],
    [p.list, p.field],
    dark ? 3.6 : 4.5,
    dark ? 0.01 : -0.01
  );
  RETINTED.forEach(name => {
    out[name] = retint(read(block, name));
  });
  out['solid-1'] = p.field;
  out['card-color'] = dark ? shift(p.field, 0.02) : p.field;

  // Accent scale: the steps of the default, in the accent's hue.
  const accent = toLch(p.accent);
  const strength = accent.c / toLch(read(block, 'blue-9')).c;
  for (let i = 1; i <= 12; i += 1) {
    const step = toLch(read(block, `blue-${i}`));
    out[`blue-${i}`] = toRgb({ l: step.l, c: step.c * strength, h: accent.h });
  }
  out['blue-9'] = p.accent;
  out['blue-10'] = shift(p.accent, dark ? 0.04 : -0.045);
  out['blue-11'] = readable(
    dark ? shift(p.accent, 0.16) : shift(p.accent, -0.05),
    [p.list, p.field, p.canvas, out['blue-3']],
    4.5,
    dark ? 0.01 : -0.01
  );
  out.brand = p.accent;

  const text = Object.entries(out).map(([k, v]) => [k, triple(v)]);
  // The AI entries follow the accent: one accent for the whole site.
  ['iris', 'violet'].forEach(family => {
    for (let i = 1; i <= 12; i += 1)
      text.push([`${family}-${i}`, triple(out[`blue-${i}`])]);
  });
  text.push(['solid-iris', triple(out['blue-3'])]);
  text.push(['border-container', triple(out['border-weak'])]);
  text.push(['alpha-3', `${p.field.join(', ')}, ${dark ? 0.86 : 0.9}`]);

  const ink = out['slate-12'];
  const sideDark = lum(p.side) < 0.2;
  const sideInk = p.sideText;
  text.push(
    ['chat-canvas', css(p.canvas)],
    ['chat-canvas-dots', dark ? rgba(ink, 0.035) : rgba(out['slate-10'], 0.14)],
    ['chat-footer', css(p.bar)],
    ['chat-header', rgba(p.bar, 0.92)],
    ['bubble-in', css(p.in)],
    ['bubble-out', css(p.out)],
    ['mac-glass', rgba(p.bar, 0.88)],
    ['mac-glass-strong', rgba(p.field, 0.92)],
    ['mac-hairline', rgba(ink, dark ? 0.08 : 0.1)],
    ['mac-hover', rgba(ink, 0.06)],
    ['mac-press', rgba(ink, 0.1)],
    ['mac-selected', rgba(ink, dark ? 0.08 : 0.09)],
    ['mac-focus', rgba(p.accent, dark ? 0.55 : 0.45)],
    ['rotta-side-bg', css(p.side)],
    ['rotta-side-12', triple(sideInk)],
    [
      'rotta-side-11',
      triple(
        readable(
          mix(sideInk, p.side, 0.74),
          [p.side],
          4.6,
          sideDark ? 0.01 : -0.01
        )
      ),
    ],
    [
      'rotta-side-10',
      triple(
        readable(
          mix(sideInk, p.side, 0.6),
          [p.side],
          4.5,
          sideDark ? 0.01 : -0.01
        )
      ),
    ],
    ['rotta-side-hover', rgba(sideInk, sideDark ? 0.08 : 0.09)],
    ['rotta-list-bg', css(p.list)],
    ['rotta-list-hover', dark ? css(mix(ink, p.list, 0.06)) : rgba(ink, 0.05)],
    ['rotta-list-active', css(mix(p.accent, p.list, dark ? 0.24 : 0.17))],
    ['rotta-list-selected', rgba(p.accent, dark ? 0.2 : 0.13)],
    ['rotta-contact-panel-bg', css(shift(p.canvas, dark ? 0.015 : -0.018))],
    // For the windows that carry their own terracotta: they fall back to it in
    // the default colours, where these do not exist.
    ['rotta-accent', css(p.accent)],
    ['rotta-accent-rgb', triple(p.accent)],
    ['rotta-accent-top', css(p.accent)],
    ['rotta-accent-bottom', css(shift(p.accent, -0.045))],
    ['rotta-accent-ink', css(out['blue-11'])],
    ['rotta-ink', css(ink)],
    ['rotta-ink-rgb', triple(ink)],
    ['rotta-paper', css(dark ? p.bar : mix(p.bar, p.field, 0.45))],
    ['rotta-card', css(dark ? shift(p.field, 0.03) : p.in)],
    ['rotta-ink-2', css(out['slate-11'])],
    ['rotta-ink-3', css(out['slate-10'])],
    ['rotta-glass', rgba(p.field, 0.88)],
    ['rotta-wall', css(p.canvas)],
    ['rotta-wall-out', css(p.out)],
    ['rotta-toast-bg', css(p.notice)],
    ['rotta-toast-ink', '#f3f6f8'],
    ['call-widget', `${p.notice.join(', ')}, ${dark ? 1 : 0.96}`]
  );
  return { list: text, raw: out, palette: p, sideDark };
};

// ---------- report ----------
export const report = () =>
  ROTTA_THEMES.filter(t => t.id !== DEFAULT_THEME).flatMap(theme =>
    ['light', 'dark'].map(mode => {
      const { raw, palette: p, list } = tokens(theme, mode);
      const get = name =>
        list
          .find(([k]) => k === name)[1]
          .split(' ')
          .map(Number);
      const white = [255, 255, 255];
      return {
        id: theme.id,
        mode,
        'texto/lista': contrast(raw['slate-12'], p.list),
        'texto/fundo': contrast(raw['slate-12'], p.canvas),
        'texto/enviado': contrast(raw['slate-12'], p.out),
        'texto/cliente': contrast(raw['slate-12'], p.in),
        'apoio/lista': contrast(raw['slate-11'], p.list),
        'apoio/enviado': contrast(raw['slate-11'], p.out),
        'hora/lista': contrast(raw['slate-10'], p.list),
        menu: contrast(get('rotta-side-12'), p.side),
        'menu apoio': contrast(get('rotta-side-11'), p.side),
        'menu título': contrast(get('rotta-side-10'), p.side),
        'branco/botão': contrast(white, p.accent),
        'link/lista': contrast(raw['blue-11'], p.list),
        aviso: contrast([243, 246, 248], p.notice),
      };
    })
  );

export const render = () => {
  const lines = [
    '/* Written by script/rotta_themes.mjs from helper/rottaThemes.js.',
    '   Do not edit by hand: change the kit and run the script again.',
    '',
    '   The default colours have no block here, so they stay as they are in',
    '   _rotta-macos.scss. */',
  ];
  ROTTA_THEMES.filter(theme => theme.id !== DEFAULT_THEME).forEach(theme => {
    const rule = (selector, mode) => {
      const { list } = tokens(theme, mode);
      lines.push('', `${selector} {`);
      list.forEach(([name, value]) => lines.push(`  --${name}: ${value};`));
      lines.push('}');
    };
    lines.push('', `/* ---------- ${theme.name} ---------- */`);
    rule(`:root[data-rotta-theme='${theme.id}']`, 'light');
    rule(`:root[data-rotta-theme='${theme.id}'] .dark`, 'dark');

    // The fade above the profile card ends in the colour of the menu.
    const sidebar = '#app aside:has(.rotta-nav-item)';
    const root = `:root[data-rotta-theme='${theme.id}']`;
    lines.push(
      '',
      `${root} ${sidebar} {`,
      `  --background-color: ${triple(hex(theme.light.side))};`,
      '}',
      '',
      `${root} .dark ${sidebar} {`,
      `  --background-color: ${triple(hex(theme.dark.side))};`,
      '}'
    );

    // A dark menu on a light page has the class "dark" (Sidebar.vue), so it
    // takes the dark tokens; the menu itself keeps its own blue.
    if (Boolean(theme.darkSidebar) !== tokens(theme, 'light').sideDark)
      throw new Error(`${theme.id}: darkSidebar does not match its colour`);
    if (theme.darkSidebar) {
      lines.push('', `${root} body:not(.dark) #app aside.dark {`);
      tokens(theme, 'light')
        .list.filter(([name]) => name.startsWith('rotta-side-'))
        .forEach(([name, value]) => lines.push(`  --${name}: ${value};`));
      lines.push('}');
    }
  });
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
