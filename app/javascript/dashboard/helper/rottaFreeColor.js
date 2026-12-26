// Any colour for any part of the chat. The person picks one colour; the light
// and dark versions come from it, keeping its hue. A colour the text could not
// be read on moves only as much as it has to.
import { hex, lum, toLch, toRgb } from './rottaThemeTokens';

const clamp = (value, min, max) => Math.min(max, Math.max(min, value));
const css = rgb => `#${rgb.map(v => v.toString(16).padStart(2, '0')).join('')}`;
const paint = (l, c, h) => css(toRgb({ l, c, h }));
const light = color => lum(hex(color));

export const isHex = value => /^#[0-9a-f]{6}$/i.test(value || '');

// min: the darkest a light background can be; dark: its version at night.
const BACKGROUNDS = {
  list: { min: 0.84, dark: 0.215, chroma: 0.35 },
  bar: { min: 0.84, dark: 0.235, chroma: 0.35 },
  canvas: { min: 0.82, dark: 0.18, chroma: 0.35 },
  out: { min: 0.78, dark: 0.36, chroma: 0.65 },
  in: { min: 0.88, dark: 0.29, chroma: 0.35 },
  field: { min: 0.9, dark: 0.26, chroma: 0.35 },
};

const background = (color, { min, dark, chroma }) => {
  const { l, c, h } = toLch(hex(color));
  const day = Math.max(l, min);
  return {
    light: l < min ? paint(day, c, h) : color,
    dark: paint(
      dark + (1 - day) * 0.22,
      Math.min(0.06, Math.max(c, 0.004) * chroma),
      h
    ),
  };
};

// White text goes on these. limit: how bright they can be.
const underWhite = (color, darkest, limit) => {
  const { l, c, h } = toLch(hex(color));
  const step = from => {
    let value = from;
    while (light(paint(value, c, h)) > limit && value > 0.1) value -= 0.005;
    return paint(value, c, h);
  };
  return {
    light: light(color) > limit ? step(l) : color,
    dark: step(clamp(l + 0.07, darkest, 0.6)),
  };
};

// The menu can be light or dark; the middle, where no text reads well, goes to
// the nearest side.
const menu = color => {
  const { l, c, h } = toLch(hex(color));
  let day = color;
  const amount = light(color);
  if (amount > 0.1 && amount < 0.42) {
    const direction = amount < 0.2 ? -0.005 : 0.005;
    let value = l;
    do {
      value += direction;
      day = paint(value, c, h);
    } while (light(day) > 0.1 && light(day) < 0.42);
  }
  const darkMenu = light(day) < 0.2;
  const tint = Math.min(0.03, c * 0.6);
  const paleInk = paint(0.94, Math.min(0.012, tint), h);
  return {
    light: day,
    dark: darkMenu
      ? paint(0.185, Math.min(0.03, c * 0.5), h)
      : paint(0.265, Math.min(0.045, c * 0.6), h),
    text: [darkMenu ? paleInk : paint(0.28, tint, h), paleInk],
    darkMenu,
  };
};

/** One colour as an option of a part, with the same shape as the ready ones. */
export const freeOption = (fieldId, value) => {
  const color = value.toLowerCase();
  const option = { id: color, isFree: true };
  if (fieldId === 'side') return { ...option, ...menu(color) };
  if (fieldId === 'accent')
    return { ...option, ...underWhite(color, 0.45, 0.18) };
  if (fieldId === 'notice')
    return { ...option, ...underWhite(color, 0.38, 0.15) };
  return { ...option, ...background(color, BACKGROUNDS[fieldId]) };
};

// ---------- the wide chart of each part ----------
export const HUES = [
  ['VERMELHO', 25],
  ['LARANJA', 50],
  ['AMBAR', 75],
  ['AMARELO', 100],
  ['LIMAO', 125],
  ['VERDE', 150],
  ['TURQUESA', 180],
  ['CIANO', 210],
  ['AZUL', 245],
  ['INDIGO', 275],
  ['ROXO', 310],
  ['ROSA', 350],
];

// Lightness and strength of each row, muted on purpose. The last one is the
// range of the greys.
const PAPER = {
  tones: [
    [0.965, 0.014],
    [0.935, 0.032],
    [0.895, 0.055],
    [0.855, 0.078],
  ],
  greys: [1, 0.86],
};
const CHARTS = {
  side: {
    tones: [
      [0.93, 0.03],
      [0.86, 0.058],
      [0.41, 0.062],
      [0.3, 0.042],
    ],
    greys: [0.98, 0.2],
  },
  out: {
    tones: [
      [0.93, 0.036],
      [0.885, 0.058],
      [0.84, 0.082],
      [0.8, 0.104],
    ],
    greys: [0.97, 0.8],
  },
  in: {
    tones: [
      [0.985, 0.008],
      [0.96, 0.02],
      [0.93, 0.036],
      [0.9, 0.055],
    ],
    greys: [1, 0.89],
  },
  accent: {
    tones: [
      [0.54, 0.125],
      [0.49, 0.1],
      [0.43, 0.082],
      [0.35, 0.06],
    ],
    greys: [0.54, 0.2],
  },
  notice: {
    tones: [
      [0.43, 0.08],
      [0.37, 0.062],
      [0.31, 0.046],
      [0.25, 0.032],
    ],
    greys: [0.42, 0.16],
  },
};
CHARTS.field = CHARTS.in;

/** Rows of [colour, hue key]: four tones of twelve hues and a row of greys. */
export const colorChart = fieldId => {
  const { tones, greys } = CHARTS[fieldId] || PAPER;
  const [from, to] = greys;
  return [
    ...tones.map(([l, c]) =>
      HUES.map(([key, degrees]) => ({
        key,
        color: paint(l, c, (degrees * Math.PI) / 180),
      }))
    ),
    HUES.map((_, i) => ({
      key: 'CINZA',
      color: paint(from + ((to - from) * i) / (HUES.length - 1), 0, 0),
    })),
  ];
};

/** How far apart two colours look, 0 for the same one. */
export const colorDistance = (a, b) => {
  const [p, q] = [a, b].map(color => {
    const { l, c, h } = toLch(hex(color));
    return [l * 100, c * Math.cos(h) * 100, c * Math.sin(h) * 100];
  });
  return Math.hypot(...p.map((value, i) => value - q[i]));
};
