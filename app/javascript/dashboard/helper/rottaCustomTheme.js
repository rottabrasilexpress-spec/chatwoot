// The custom combination: one colour for each part of the chat. Each part has a
// short list of picks that match, and also takes any colour (rottaFreeColor.js),
// kept as "#rrggbb" in the place of the name. In the short list, inside a part the options share lightness and strength and
// only change hue, so any mix still belongs together and stays readable
// (rottaCustomTheme.spec.js measures the mixes). Each option carries its light
// and dark version, so one pick serves both.
//
// The text is not a choice: it is worked out from the backgrounds.
import { freeOption, isHex } from './rottaFreeColor';
import { ROTTA_THEMES } from './rottaThemes';

export const CUSTOM_THEME = 'personalizada';

export const CUSTOM_FIELDS = [
  {
    id: 'side',
    options: [
      {
        id: 'areia',
        name: 'Areia',
        light: '#E8D8C3',
        dark: '#2C271C',
        text: ['#332819', '#EEEBE4'],
      },
      {
        id: 'argila',
        name: 'Argila',
        light: '#E5D0C7',
        dark: '#2C221F',
        text: ['#37251E', '#F2E9E6'],
      },
      {
        id: 'salvia',
        name: 'Sálvia',
        light: '#D3DDCC',
        dark: '#1D2721',
        text: ['#252D1E', '#E6EDE9'],
      },
      {
        id: 'nevoa',
        name: 'Névoa',
        light: '#D3DDE7',
        dark: '#1C252E',
        text: ['#1E2B38', '#E6ECF2'],
      },
      {
        id: 'lavanda',
        name: 'Lavanda',
        light: '#DDD3E5',
        dark: '#28232E',
        text: ['#2F2635', '#EDEAF1'],
      },
      {
        id: 'pedra',
        name: 'Pedra',
        light: '#DBDAD6',
        dark: '#222221',
        text: ['#2D2A20', '#ECECE4'],
      },
      {
        id: 'noite',
        name: 'Azul-noite',
        light: '#263442',
        dark: '#0C131B',
        text: ['#E6ECF2', '#E6ECF2'],
        darkMenu: true,
      },
      {
        id: 'mata',
        name: 'Mata',
        light: '#23372C',
        dark: '#0C1510',
        text: ['#E6EDE9', '#E6EDE9'],
        darkMenu: true,
      },
    ],
  },
  {
    id: 'list',
    options: [
      { id: 'gelo', name: 'Gelo', light: '#F0F4F8', dark: '#151A21' },
      { id: 'linho', name: 'Linho', light: '#F6F1E9', dark: '#1C1915' },
      { id: 'areia', name: 'Areia', light: '#F1E6D4', dark: '#262119' },
      { id: 'salvia', name: 'Sálvia', light: '#EAF3E5', dark: '#181D19' },
      { id: 'nevoa', name: 'Névoa', light: '#DFE9F3', dark: '#171F28' },
      { id: 'argila', name: 'Argila', light: '#F5E7E2', dark: '#251B1A' },
      { id: 'lavanda', name: 'Lavanda', light: '#EDE8F3', dark: '#201C25' },
      { id: 'pedra', name: 'Pedra', light: '#ECEBEA', dark: '#1E1E1D' },
    ],
  },
  {
    id: 'bar',
    options: [
      { id: 'areia', name: 'Areia', light: '#F4EDE2', dark: '#25211A' },
      { id: 'salvia', name: 'Sálvia', light: '#E5ECDF', dark: '#1B241E' },
      { id: 'nevoa', name: 'Névoa', light: '#DFE7EF', dark: '#1B232D' },
      { id: 'argila', name: 'Argila', light: '#EFE2DE', dark: '#271E1C' },
      { id: 'lavanda', name: 'Lavanda', light: '#E6E2EC', dark: '#232028' },
      { id: 'pedra', name: 'Pedra', light: '#E7E6E3', dark: '#1F1F1F' },
    ],
  },
  {
    id: 'canvas',
    options: [
      { id: 'bege', name: 'Bege', light: '#EFEAE2', dark: '#0B141A' },
      { id: 'areia', name: 'Areia', light: '#ECE0D0', dark: '#191610' },
      { id: 'salvia', name: 'Sálvia', light: '#E2EBDF', dark: '#111612' },
      { id: 'nevoa', name: 'Névoa', light: '#DCE6EF', dark: '#10171F' },
      { id: 'argila', name: 'Argila', light: '#ECDDD8', dark: '#1A1312' },
      { id: 'lavanda', name: 'Lavanda', light: '#E7E1ED', dark: '#16131A' },
      { id: 'pedra', name: 'Pedra', light: '#E6E5E4', dark: '#131312' },
    ],
  },
  {
    id: 'out',
    options: [
      { id: 'musgo', name: 'Verde-musgo', light: '#D5E4C6', dark: '#35452F' },
      { id: 'folha', name: 'Folha', light: '#B7DCC5', dark: '#2A4939' },
      { id: 'agua', name: 'Água', light: '#BBDBDC', dark: '#2C494D' },
      { id: 'ceu', name: 'Céu', light: '#C1D4E7', dark: '#33455A' },
      { id: 'lavanda', name: 'Lavanda', light: '#D6CCE3', dark: '#493E55' },
      { id: 'rosa', name: 'Rosa-argila', light: '#E8CBC5', dark: '#573C36' },
      { id: 'trigo', name: 'Trigo', light: '#E7D8B6', dark: '#4F442C' },
    ],
  },
  {
    id: 'in',
    options: [
      { id: 'marfim', name: 'Marfim', light: '#FFFDF6', dark: '#2E2C29' },
      { id: 'branco', name: 'Branco', light: '#FFFFFF', dark: '#303030' },
      { id: 'gelo', name: 'Gelo', light: '#EDF7FF', dark: '#293037' },
      { id: 'salvia', name: 'Sálvia', light: '#F0FAEE', dark: '#29302A' },
      { id: 'rosado', name: 'Rosado', light: '#FFF2EF', dark: '#352B29' },
      { id: 'lavanda', name: 'Lavanda', light: '#F7F0FD', dark: '#302D36' },
    ],
  },
  {
    id: 'field',
    options: [
      { id: 'marfim', name: 'Marfim', light: '#FDFBF7', dark: '#262420' },
      { id: 'branco', name: 'Branco', light: '#FFFFFF', dark: '#2A2A29' },
      { id: 'gelo', name: 'Gelo', light: '#EDF7FE', dark: '#1F262D' },
      { id: 'salvia', name: 'Sálvia', light: '#EFF9ED', dark: '#202621' },
      { id: 'rosado', name: 'Rosado', light: '#FFF1EF', dark: '#2B2220' },
      { id: 'lavanda', name: 'Lavanda', light: '#F7F0FD', dark: '#27232C' },
    ],
  },
  {
    id: 'accent',
    options: [
      { id: 'terracota', name: 'Terracota', light: '#B05C36', dark: '#B25C33' },
      { id: 'ocre', name: 'Ocre', light: '#8B6326', dark: '#956C2D' },
      { id: 'mata', name: 'Mata', light: '#2F6B57', dark: '#3F8269' },
      { id: 'petroleo', name: 'Petróleo', light: '#296872', dark: '#367B89' },
      { id: 'azul', name: 'Azul-noite', light: '#2F5D86', dark: '#3F76A8' },
      { id: 'ameixa', name: 'Ameixa', light: '#674D83', dark: '#8265A3' },
      { id: 'vinho', name: 'Vinho', light: '#8C4A4F', dark: '#A85A60' },
      { id: 'grafite', name: 'Grafite', light: '#484E54', dark: '#6C727A' },
    ],
  },
  {
    id: 'notice',
    options: [
      { id: 'noite', name: 'Azul-noite', light: '#1F3247', dark: '#2C4560' },
      { id: 'azul', name: 'Azul', light: '#24507A', dark: '#2C4F78' },
      { id: 'mata', name: 'Mata', light: '#23392F', dark: '#26453A' },
      { id: 'petroleo', name: 'Petróleo', light: '#1D444A', dark: '#234F57' },
      { id: 'ameixa', name: 'Ameixa', light: '#392C47', dark: '#4A3C5B' },
      { id: 'vinho', name: 'Vinho', light: '#4C2A2D', dark: '#5F393B' },
      { id: 'grafite', name: 'Grafite', light: '#2E3133', dark: '#3F4347' },
    ],
  },
];

// Where the custom combination starts: the closest picks to each ready one.
export const CUSTOM_STARTS = {
  atual: {
    side: 'areia',
    list: 'gelo',
    bar: 'areia',
    canvas: 'bege',
    out: 'musgo',
    in: 'marfim',
    field: 'marfim',
    accent: 'terracota',
    notice: 'noite',
  },
  linho: {
    side: 'areia',
    list: 'linho',
    bar: 'areia',
    canvas: 'areia',
    out: 'musgo',
    in: 'marfim',
    field: 'marfim',
    accent: 'terracota',
    notice: 'noite',
  },
  salvia: {
    side: 'salvia',
    list: 'salvia',
    bar: 'salvia',
    canvas: 'bege',
    out: 'folha',
    in: 'marfim',
    field: 'salvia',
    accent: 'mata',
    notice: 'mata',
  },
  nevoa: {
    side: 'nevoa',
    list: 'nevoa',
    bar: 'nevoa',
    canvas: 'pedra',
    out: 'musgo',
    in: 'branco',
    field: 'gelo',
    accent: 'azul',
    notice: 'azul',
  },
  noite: {
    side: 'noite',
    list: 'gelo',
    bar: 'pedra',
    canvas: 'bege',
    out: 'musgo',
    in: 'marfim',
    field: 'marfim',
    accent: 'terracota',
    notice: 'noite',
  },
  argila: {
    side: 'argila',
    list: 'argila',
    bar: 'argila',
    canvas: 'argila',
    out: 'musgo',
    in: 'rosado',
    field: 'rosado',
    accent: 'vinho',
    notice: 'vinho',
  },
};

export const optionOf = (field, id) =>
  field.options.find(option => option.id === id) ||
  (isHex(id) ? freeOption(field.id, id) : undefined);

/** Keeps the known picks; anything missing or unknown takes the default. */
export const cleanColors = colors =>
  Object.fromEntries(
    CUSTOM_FIELDS.map(field => {
      const id = colors?.[field.id];
      return [
        field.id,
        optionOf(field, id) ? id : CUSTOM_STARTS.atual[field.id],
      ];
    })
  );

/** The picks as a theme with the same shape as the ready ones. */
export const customTheme = colors => {
  const picks = cleanColors(colors);
  const options = CUSTOM_FIELDS.map(field => [
    field.id,
    optionOf(field, picks[field.id]),
  ]);
  const side = Object.fromEntries(options).side;
  const palette = (mode, index) => ({
    ...Object.fromEntries(options.map(([id, option]) => [id, option[mode]])),
    sideText: side.text[index],
  });
  return {
    id: CUSTOM_THEME,
    name: 'Personalizada',
    darkSidebar: Boolean(side.darkMenu),
    light: palette('light', 0),
    dark: palette('dark', 1),
  };
};

export const startFrom = themeId =>
  cleanColors(CUSTOM_STARTS[themeId] || CUSTOM_STARTS[ROTTA_THEMES[0].id]);
