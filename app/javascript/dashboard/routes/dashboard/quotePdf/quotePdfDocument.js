// Desenha o orçamento em PDF (A4, vetor) no modelo de talão aprovado em
// dezembro de 2026: moldura, cabeçalho com logo e contatos, caixa do
// documento, faixas azuis, grades rótulo/valor, totais em laranja-claro,
// inventário com marca d'água, observações e assinaturas.
//
// O conteúdo se adapta ao orçamento: uma ou mais opções, com ou sem serviços,
// paradas na rota e inventários longos, que continuam em páginas seguintes
// com cabeçalho reduzido e "Página X de Y" no rodapé.
import { DEFAULT_VALIDITY_DAYS, ROTTA_COMPANY } from './quoteCompany.js';
import { fold, joinWithAnd } from './quoteParser.js';

const COLOR = {
  navy: [11, 36, 70],
  orange: [242, 121, 20],
  orangeSoft: [253, 235, 220],
  label: [233, 238, 245],
  soft: [169, 182, 200],
  muted: [85, 99, 122],
  ink: [20, 34, 58],
  white: [255, 255, 255],
};
const PT = 25.4 / 72;
const FRAME = { x: 9, y: 9, w: 192, h: 273 };
const FRAME_RIGHT = FRAME.x + FRAME.w;
const FRAME_BOTTOM = FRAME.y + FRAME.h;
const LINE = {
  frame: 1.4 * PT,
  rule: 0.9 * PT,
  cell: 0.6 * PT,
  soft: 0.5 * PT,
  sign: 0.7 * PT,
  box: 0.8 * PT,
};
const PAD_X = 2.4;
const PAD_Y = 1.05;
const SIZE = { body: 8.6, label: 7.8, sub: 7.9, bar: 7.8 };

export const QUOTE_ASSET_SIZES = {
  logo: { w: 900, h: 278 },
  mark: { w: 420, h: 388 },
};

const lineHeight = (size, factor = 1.35) => size * PT * factor;
const capHeight = size => size * PT * 0.7;
const pad2 = number => String(number).padStart(2, '0');

// --- Texto -----------------------------------------------------------------

const CP1252_EXTRA = '€‚ƒ„…†‡ˆ‰Š‹ŒŽ‘’“”•–—˜™š›œžŸ';

// As fontes padrão do PDF usam WinAnsi: o que não existe nela sai do texto.
export const pdfSafe = text =>
  Array.from(
    String(text ?? '')
      .replace(/[\u2192\u2794\u27A1\u27F6]/g, '-')
      .replace(/[\u2010-\u2012]/g, '-')
      .replace(/[\u00A0\u2007\u202F]/g, ' ')
  )
    .filter(char => {
      const code = char.codePointAt(0);
      return (
        (code >= 0x20 && code <= 0x7e) ||
        (code >= 0xa0 && code <= 0xff) ||
        CP1252_EXTRA.includes(char)
      );
    })
    .join('')
    .replace(/\s+/g, ' ')
    .trim();

export const formatMoney = value => {
  const [integer, cents] = Math.abs(Number(value)).toFixed(2).split('.');
  return `R$ ${integer.replace(/\B(?=(\d{3})+(?!\d))/g, '.')},${cents}`;
};

const ensurePeriod = text => (/[.!?]$/.test(text) ? text : `${text}.`);
const lowerFirst = text =>
  /^[A-ZÀ-Ú][a-zà-ú]/.test(text)
    ? text.charAt(0).toLowerCase() + text.slice(1)
    : text;

// --- Datas e número ----------------------------------------------------------

const saoPauloDay = now => {
  const [year, month, day] = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'America/Sao_Paulo',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  })
    .format(now)
    .split('-')
    .map(Number);
  return Date.UTC(year, month - 1, day);
};

const formatDate = utc => {
  const date = new Date(utc);
  return `${pad2(date.getUTCDate())}/${pad2(date.getUTCMonth() + 1)}/${date.getUTCFullYear()}`;
};

const NUMBER_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

// O mesmo orçamento gera sempre o mesmo número (dois hashes de 32 bits).
/* eslint-disable no-bitwise */
export const quoteNumber = data => {
  const key = JSON.stringify([
    data.client,
    data.route.map(point => point.value),
    data.options.map(option => option.value),
    data.items.map(item => [item.qty, item.name]),
  ]);
  let first = 0x811c9dc5;
  let second = 0x9e3779b9;
  Array.from(key).forEach(char => {
    const code = char.codePointAt(0);
    first = Math.imul(first ^ code, 0x01000193) >>> 0;
    second = Math.imul(second ^ code, 0x5bd1e995) >>> 0;
    second = (second ^ (second >>> 15)) >>> 0;
  });
  let out = '';
  [first, second].forEach(hash => {
    let rest = hash;
    for (let index = 0; index < 4; index += 1) {
      out += NUMBER_ALPHABET[rest % NUMBER_ALPHABET.length];
      rest = Math.floor(rest / NUMBER_ALPHABET.length);
    }
  });
  return `RBX-${out}`;
};
/* eslint-enable no-bitwise */

export const quoteFileName = data => {
  const slug = fold(data.client || 'cliente')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '')
    .split('-')
    .map(word => word.charAt(0).toUpperCase() + word.slice(1))
    .join('-');
  return `Orcamento-Rotta-${slug || 'Cliente'}.pdf`;
};

const validityDaysOf = data => {
  const note = data.notes.find(entry => entry.key === 'VALIDADE');
  if (!note) return DEFAULT_VALIDITY_DAYS;
  const days = Number(note.value.match(/(\d+)\s*dias?/i)?.[1]);
  if (days > 0) return days;
  return /SEMANA/.test(fold(note.value)) ? 7 : DEFAULT_VALIDITY_DAYS;
};

// --- Conteúdo derivado -------------------------------------------------------

const optionTitle = (option, index, total) => {
  if (total < 2) return option.name;
  return `Opção ${option.number || index + 1}: ${option.name}`;
};

const servicesOption = options =>
  options.find(option => fold(option.name).includes('SERVIC')) || options[0];

const servicePhrase = service => {
  const name = service.name.toLowerCase();
  if (service.amount !== null) return name;
  return service.total ? `${service.total} ${name}` : name;
};

const optionDetail = (option, data) => {
  if (option.detail) return option.detail;
  const included = data.services.filter(service => service.included);
  if (option !== servicesOption(data.options) || !included.length) return '';
  // Com muitos serviços a frase vira uma lista enorme; a tabela abaixo já
  // mostra cada um.
  if (included.length > 4) {
    return `Inclui transporte e os ${included.length} serviços listados abaixo`;
  }
  return `Inclui ${joinWithAnd(['transporte', ...included.map(servicePhrase)])}`;
};

const serviceCell = place =>
  place ? `${place.qty}${place.action ? ` ${place.action}` : ''}` : '—';

const buildNotes = (data, validityDays, validUntil) => {
  const byKey = key =>
    data.notes.find(note => note.key === key || note.key.startsWith(key));
  const validity = byKey('VALIDADE');
  const validityRest = validity?.value.split(/\.\s+/).slice(1).join('. ');
  const service = byKey('ATENDIMENTO');
  const formal = byKey('FORMALIZACAO');
  const formalText =
    !formal || /^APOS (A )?APROVACAO\b/.test(fold(formal.value))
      ? 'o contrato é emitido após a aprovação deste orçamento.'
      : ensurePeriod(lowerFirst(formal.value));
  const standard = [
    {
      label: 'Validade',
      text: `${validityDays} dias corridos, até ${validUntil}.${validityRest ? ` ${ensurePeriod(validityRest)}` : ''}`,
    },
    {
      label: 'Atendimento',
      text: ensurePeriod(
        lowerFirst(service?.value || 'conforme disponibilidade operacional')
      ),
    },
    { label: 'Formalização', text: formalText },
  ];
  const others = data.notes
    .filter(note => ![validity, service, formal].includes(note))
    .map(note => ({
      label: note.label,
      text: ensurePeriod(note.label ? lowerFirst(note.value) : note.value),
    }));
  return [...standard, ...others];
};

// --- Desenho -----------------------------------------------------------------

const createPainter = (doc, assets) => {
  const fill = color => doc.setFillColor(color[0], color[1], color[2]);
  const stroke = color => doc.setDrawColor(color[0], color[1], color[2]);
  const font = (size, style = 'normal', color = COLOR.ink) => {
    doc.setFont('helvetica', style);
    doc.setFontSize(size);
    doc.setTextColor(color[0], color[1], color[2]);
  };
  const width = (text, size, style = 'normal', spacing = 0) => {
    doc.setFont('helvetica', style);
    doc.setFontSize(size);
    return (
      doc.getTextWidth(text) +
      spacing * Math.max(0, Array.from(text).length - 1)
    );
  };
  const text = (value, x, baseline, options = {}) => {
    const {
      size = SIZE.body,
      style = 'normal',
      color = COLOR.ink,
      align = 'left',
      spacing = 0,
    } = options;
    const safe = pdfSafe(value);
    if (!safe) return;
    font(size, style, color);
    let left = x;
    if (align !== 'left') {
      const measured = width(safe, size, style, spacing);
      left = align === 'center' ? x - measured / 2 : x - measured;
    }
    doc.text(safe, left, baseline, spacing ? { charSpace: spacing } : {});
  };
  const wrap = (value, size, style, maxWidth) => {
    doc.setFont('helvetica', style);
    doc.setFontSize(size);
    return doc.splitTextToSize(pdfSafe(value), maxWidth);
  };
  const hline = (x1, x2, y, weight = LINE.cell, color = COLOR.navy) => {
    doc.setLineWidth(weight);
    stroke(color);
    doc.line(x1, y, x2, y);
  };
  const vline = (x, y1, y2, weight = LINE.cell, color = COLOR.navy) => {
    doc.setLineWidth(weight);
    stroke(color);
    doc.line(x, y1, x, y2);
  };
  const box = (x, y, w, h, color) => {
    fill(color);
    doc.rect(x, y, w, h, 'F');
  };
  const image = (name, data, x, y, w, h) =>
    doc.addImage(data, 'PNG', x, y, w, h, name, 'FAST');
  return {
    fill,
    stroke,
    font,
    width,
    text,
    wrap,
    hline,
    vline,
    box,
    image,
    assets,
  };
};

export const buildQuotePdf = (
  JsPdf,
  data,
  assets,
  { now = new Date(), compress = true } = {}
) => {
  const doc = new JsPdf({ unit: 'mm', format: 'a4', compress });
  const paint = createPainter(doc, assets);
  const today = saoPauloDay(now);
  const validityDays = validityDaysOf(data);
  const issuedAt = formatDate(today);
  const validUntil = formatDate(today + validityDays * 86400000);
  const number = quoteNumber(data);
  const options = data.options;
  const pricedOptions = options.filter(option => option.value !== null);
  const services = data.services.filter(service => service.included);
  const notes = buildNotes(data, validityDays, validUntil);
  let y = FRAME.y;
  let continuationPages = 0;

  doc.setProperties({
    title: `Orçamento ${number} - ${data.client}`,
    subject: 'Orçamento de mudança',
    author: ROTTA_COMPANY.legalName,
    creator: 'RottaWoot',
  });

  // Cabeçalho completo (primeira página).
  const drawHeader = () => {
    const docBoxWidth = 58;
    const docX = FRAME_RIGHT - docBoxWidth;
    const contactSize = 8.4;
    const contactStep = lineHeight(contactSize, 1.62);
    const contacts = [
      ['whatsapp', ROTTA_COMPANY.phone],
      ['mail', ROTTA_COMPANY.email],
      ['web', ROTTA_COMPANY.site],
      ['instagram', ROTTA_COMPANY.instagram],
    ];
    const titleStep = lineHeight(15, 1.2);
    const numberStep = lineHeight(10, 1.2);
    const rowStep = lineHeight(8.2) + 1.4;
    const updatedStep = data.updated ? lineHeight(7.6, 1.3) : 0;
    const docContent =
      titleStep + 0.5 + numberStep + updatedStep + 2 + 2 * rowStep;
    const height =
      Math.max(contacts.length * contactStep, 15.5, docContent) + 7.2;

    const logoHeight = 15.5;
    const logoWidth =
      (logoHeight * QUOTE_ASSET_SIZES.logo.w) / QUOTE_ASSET_SIZES.logo.h;
    const logoX = FRAME.x + 6;
    paint.image(
      'logo',
      assets.logo,
      logoX,
      y + (height - logoHeight) / 2,
      logoWidth,
      logoHeight
    );

    const contactsX = logoX + logoWidth + 7;
    let contactTop = y + (height - contacts.length * contactStep) / 2;
    contacts.forEach(([icon, value]) => {
      const iconSize = 3.6;
      paint.image(
        `icon-${icon}`,
        assets.icons[icon],
        contactsX,
        contactTop + (contactStep - iconSize) / 2,
        iconSize,
        iconSize
      );
      paint.text(
        value,
        contactsX + iconSize + 2,
        contactTop + contactStep / 2 + capHeight(contactSize) / 2,
        { size: contactSize, color: COLOR.navy }
      );
      contactTop += contactStep;
    });

    paint.vline(docX, y, y + height, LINE.rule);
    const innerLeft = docX + 5;
    const innerRight = FRAME_RIGHT - 5;
    let cursor = y + (height - docContent) / 2;
    paint.text('Orçamento', innerLeft, cursor + titleStep * 0.78, {
      size: 15,
      style: 'bold',
      color: COLOR.navy,
      spacing: 0.15 * PT,
    });
    cursor += titleStep + 0.5;
    paint.text(`Nº ${number}`, innerLeft, cursor + numberStep * 0.78, {
      size: 10,
      style: 'bold',
      color: COLOR.orange,
    });
    cursor += numberStep;
    if (data.updated) {
      paint.text('Versão atualizada', innerLeft, cursor + updatedStep * 0.78, {
        size: 7.6,
        color: COLOR.muted,
      });
      cursor += updatedStep;
    }
    cursor += 2;
    [
      ['Emitido em', issuedAt],
      ['Válido até', validUntil],
    ].forEach(([label, value]) => {
      paint.hline(innerLeft, innerRight, cursor, LINE.soft, COLOR.soft);
      const baseline = cursor + rowStep / 2 + capHeight(8.2) / 2;
      paint.text(label, innerLeft, baseline, { size: 8.2, color: COLOR.muted });
      paint.text(value, innerRight, baseline, {
        size: 8.2,
        style: 'bold',
        color: COLOR.navy,
        align: 'right',
      });
      cursor += rowStep;
    });

    y += height;
    paint.hline(FRAME.x, FRAME_RIGHT, y, LINE.rule);
  };

  // Corta o texto com reticências até caber na largura.
  const clip = (value, maxWidth, size, style = 'normal') => {
    let safe = pdfSafe(value);
    if (paint.width(safe, size, style) <= maxWidth) return safe;
    while (safe.length > 1 && paint.width(`${safe}…`, size, style) > maxWidth) {
      safe = safe.slice(0, -1);
    }
    return `${safe.trimEnd()}…`;
  };

  // Cabeçalho reduzido das páginas seguintes.
  const drawCompactHeader = () => {
    const height = 14;
    const logoHeight = 8.6;
    const logoWidth =
      (logoHeight * QUOTE_ASSET_SIZES.logo.w) / QUOTE_ASSET_SIZES.logo.h;
    paint.image(
      'logo',
      assets.logo,
      FRAME.x + 6,
      y + (height - logoHeight) / 2,
      logoWidth,
      logoHeight
    );
    const right = FRAME_RIGHT - 6;
    paint.text(`Orçamento Nº ${number}`, right, y + 6.1, {
      size: 9.6,
      style: 'bold',
      color: COLOR.navy,
      align: 'right',
    });
    const suffix = ' | continuação';
    const room =
      right - (FRAME.x + 6 + logoWidth + 8) - paint.width(pdfSafe(suffix), 7.9);
    paint.text(`${clip(data.client, room, 7.9)}${suffix}`, right, y + 10.3, {
      size: 7.9,
      color: COLOR.muted,
      align: 'right',
    });
    y += height;
    paint.hline(FRAME.x, FRAME_RIGHT, y, LINE.rule);
  };

  const newPage = () => {
    doc.addPage();
    continuationPages += 1;
    y = FRAME.y;
    drawCompactHeader();
  };

  const fits = height => y + height <= FRAME_BOTTOM + 0.01;

  const BAR_HEIGHT = lineHeight(SIZE.bar) + 2;
  const drawBar = title => {
    paint.box(FRAME.x, y, FRAME.w, BAR_HEIGHT, COLOR.navy);
    const label = pdfSafe(title).toUpperCase();
    const spacing = 0.22 * SIZE.bar * PT;
    paint.text(
      label,
      FRAME.x + FRAME.w / 2 + spacing / 2,
      y + BAR_HEIGHT / 2 + capHeight(SIZE.bar) / 2,
      {
        size: SIZE.bar,
        style: 'bold',
        color: COLOR.white,
        align: 'center',
        spacing,
      }
    );
    y += BAR_HEIGHT;
  };

  // Uma linha de tabela. cells: [{ w, lines | text, size, style, color,
  // align, fill, sub, subColor }]. Devolve a altura usada.
  const measureCell = cell => {
    const size = cell.size || SIZE.body;
    const style = cell.style || 'normal';
    const inner = cell.w - 2 * PAD_X;
    const lines = cell.text ? paint.wrap(cell.text, size, style, inner) : [];
    const subLines = cell.sub
      ? paint.wrap(cell.sub, SIZE.sub, 'normal', inner)
      : [];
    const height =
      lines.length * lineHeight(size) +
      (subLines.length ? 0.2 + subLines.length * lineHeight(SIZE.sub, 1.3) : 0);
    return { ...cell, size, style, lines, subLines, height };
  };

  const rowHeight = (cells, minHeight = 0) =>
    Math.max(
      minHeight,
      lineHeight(SIZE.body) + 2 * PAD_Y,
      ...cells.map(cell => measureCell(cell).height + 2 * (cell.padY ?? PAD_Y))
    );

  const drawRow = (cells, { minHeight = 0, bottomLine = true } = {}) => {
    const measured = cells.map(measureCell);
    const height = rowHeight(cells, minHeight);
    let x = FRAME.x;
    measured.forEach((cell, index) => {
      if (cell.fill) paint.box(x, y, cell.w, height, cell.fill);
      const padY = cell.padY ?? PAD_Y;
      const blockTop =
        cell.valign === 'top' ? y + padY : y + (height - cell.height) / 2;
      let baseline = blockTop;
      const anchor =
        {
          center: x + cell.w / 2,
          right: x + cell.w - PAD_X,
        }[cell.align] ?? x + PAD_X;
      cell.lines.forEach(line => {
        const step = lineHeight(cell.size);
        paint.text(
          line,
          anchor,
          baseline + step / 2 + capHeight(cell.size) / 2,
          {
            size: cell.size,
            style: cell.style,
            color: cell.color || COLOR.ink,
            align: cell.align || 'left',
            spacing: cell.spacing || 0,
          }
        );
        baseline += step;
      });
      if (cell.subLines.length) baseline += 0.2;
      cell.subLines.forEach(line => {
        const step = lineHeight(SIZE.sub, 1.3);
        paint.text(
          line,
          anchor,
          baseline + step / 2 + capHeight(SIZE.sub) / 2,
          {
            size: SIZE.sub,
            color: cell.subColor || COLOR.muted,
            align: cell.align || 'left',
          }
        );
        baseline += step;
      });
      if (index > 0) paint.vline(x, y, y + height);
      x += cell.w;
    });
    y += height;
    if (bottomLine) paint.hline(FRAME.x, FRAME_RIGHT, y);
    return height;
  };

  const labelCell = (text, w) => ({
    text,
    w,
    size: SIZE.label,
    style: 'bold',
    color: COLOR.navy,
    fill: COLOR.label,
    spacing: 0.04 * SIZE.label * PT,
    upper: true,
  });
  const upper = cell =>
    cell.upper ? { ...cell, text: cell.text.toUpperCase() } : cell;
  const row = (cells, rowOptions) => drawRow(cells.map(upper), rowOptions);
  const headCell = (text, w, align = 'center') => ({
    ...labelCell(text, w),
    align,
  });

  // Tabela que pode passar da página: na página seguinte a barra volta com
  // "(continuação)" e o cabeçalho das colunas se repete.
  const measureRow = cells => rowHeight(cells.map(upper));
  const drawTable = (title, headCells, rows) => {
    const headHeight = headCells ? measureRow(headCells) : 0;
    const first = rows.length ? measureRow(rows[0]) : 0;
    if (!fits(BAR_HEIGHT + headHeight + first)) newPage();
    drawBar(title);
    if (headCells) row(headCells);
    rows.forEach(cells => {
      if (!fits(measureRow(cells))) {
        newPage();
        drawBar(`${title} (continuação)`);
        if (headCells) row(headCells);
      }
      row(cells);
    });
  };

  // --- Seções ---

  const LABEL_WIDE = 26;
  const LABEL_NARROW = 28;
  const pairWidth = (FRAME.w - LABEL_WIDE - LABEL_NARROW) / 2;

  const drawClient = () => {
    drawTable('Cliente', null, [
      [
        labelCell('Nome', LABEL_WIDE),
        { text: data.client, w: FRAME.w - LABEL_WIDE },
      ],
    ]);
  };

  const pairRows = pairs => {
    const rows = [];
    for (let index = 0; index < pairs.length; index += 2) {
      const [left, right] = [pairs[index], pairs[index + 1]];
      rows.push(
        right
          ? [
              labelCell(left[0], LABEL_WIDE),
              { text: left[1], w: pairWidth },
              labelCell(right[0], LABEL_NARROW),
              { text: right[1], w: pairWidth },
            ]
          : [
              labelCell(left[0], LABEL_WIDE),
              { text: left[1], w: FRAME.w - LABEL_WIDE },
            ]
      );
    }
    return rows;
  };

  const drawRoute = () => {
    const simple =
      data.route.length === 2 &&
      data.route[0].kind === 'origin' &&
      data.route[1].kind === 'destination';
    const meta = [
      ['Coleta', data.collection],
      ['Modalidade', data.modality],
      ['Entrega', data.delivery],
    ].filter(([, value]) => value);
    const rows = simple
      ? pairRows([
          [data.route[0].label, data.route[0].value],
          [data.route[1].label, data.route[1].value],
          ...meta,
        ])
      : [
          ...data.route.map(point => [
            labelCell(point.label, LABEL_WIDE),
            { text: point.value, w: FRAME.w - LABEL_WIDE },
          ]),
          ...pairRows(meta),
        ];
    drawTable('Rota e atendimento', null, rows);
  };

  const VALUE_WIDTH = 46;
  const ITEM_WIDTH = 13;
  const drawOptions = () => {
    drawTable(
      'Orçamento',
      [
        headCell('Item', ITEM_WIDTH),
        headCell('Descrição', FRAME.w - ITEM_WIDTH - VALUE_WIDTH),
        headCell('Valor', VALUE_WIDTH, 'right'),
      ],
      options.map((option, index) => [
        {
          text: String(option.number || index + 1),
          w: ITEM_WIDTH,
          align: 'center',
          color: COLOR.muted,
        },
        {
          text: optionTitle(option, index, options.length),
          sub: optionDetail(option, data),
          w: FRAME.w - ITEM_WIDTH - VALUE_WIDTH,
          style: 'bold',
          color: COLOR.navy,
        },
        {
          text: option.value === null ? '—' : formatMoney(option.value),
          w: VALUE_WIDTH,
          align: 'right',
          style: 'bold',
          color: COLOR.navy,
        },
      ])
    );

    const sums = pricedOptions.length <= 3 ? pricedOptions : [];
    const payText = data.installments
      ? `Parcelamos em até ${data.installments.count}x no cartão de crédito`
      : `Valores válidos até ${validUntil}`;
    const sumCells = sums.map((option, index) => ({
      w: VALUE_WIDTH,
      fill: COLOR.orangeSoft,
      text:
        sums.length > 1 || options.length > 1
          ? `TOTAL OPÇÃO ${option.number || options.indexOf(option) + 1}`
          : 'VALOR TOTAL',
      size: 7.4,
      style: 'bold',
      color: COLOR.muted,
      spacing: 0.05 * 7.4 * PT,
      value: formatMoney(option.value),
      key: index,
    }));
    const height = 2 * 1.4 + lineHeight(7.4) + lineHeight(11, 1.15);
    if (!fits(height)) {
      newPage();
      drawBar('Orçamento (continuação)');
    }
    let x = FRAME.x;
    const payWidth = FRAME.w - VALUE_WIDTH * sumCells.length;
    paint.text(payText, x + PAD_X, y + height / 2 + capHeight(SIZE.body) / 2, {
      size: SIZE.body,
      style: 'bold',
      color: COLOR.navy,
    });
    x += payWidth;
    sumCells.forEach(cell => {
      paint.box(x, y, cell.w, height, cell.fill);
      paint.vline(x, y, y + height);
      const labelBase = y + 1.4 + lineHeight(7.4) / 2 + capHeight(7.4) / 2;
      paint.text(cell.text, x + PAD_X, labelBase, {
        size: 7.4,
        style: 'bold',
        color: COLOR.muted,
        spacing: cell.spacing,
      });
      paint.text(
        cell.value,
        x + PAD_X,
        y +
          1.4 +
          lineHeight(7.4) +
          lineHeight(11, 1.15) / 2 +
          capHeight(11) / 2,
        { size: 11, style: 'bold', color: COLOR.navy }
      );
      x += cell.w;
    });
    y += height;
    paint.hline(FRAME.x, FRAME_RIGHT, y);
  };

  const drawServices = () => {
    if (!services.length) return;
    const target = servicesOption(options);
    const title =
      options.length > 1 && target
        ? `Serviços inclusos na opção ${target.number || options.indexOf(target) + 1}`
        : 'Serviços inclusos';
    const totalText = service =>
      service.amount !== null
        ? formatMoney(service.amount)
        : String(service.total ?? '—');
    // A coluna Total cresce quando algum serviço tem valor em reais.
    const totalWidth = Math.max(
      22,
      ...services.map(
        service =>
          paint.width(pdfSafe(totalText(service)), SIZE.body, 'bold') +
          2 * PAD_X +
          1
      )
    );
    const columns = [FRAME.w - 34 - 34 - totalWidth, 34, 34, totalWidth];
    drawTable(
      title,
      [
        headCell('Serviço', columns[0]),
        headCell('Na origem', columns[1]),
        headCell('No destino', columns[2]),
        headCell('Total', columns[3]),
      ],
      services.map(service => [
        { text: service.name, w: columns[0], style: 'bold', color: COLOR.navy },
        { text: serviceCell(service.origin), w: columns[1], align: 'center' },
        {
          text: serviceCell(service.destination),
          w: columns[2],
          align: 'center',
        },
        {
          text: totalText(service),
          w: columns[3],
          align: 'center',
          style: 'bold',
          color: COLOR.navy,
        },
      ])
    );
  };

  // Observações + assinaturas: medidas antes para caber juntas.
  const NOTE_SIZE = 8.4;
  const NOTE_STEP = lineHeight(NOTE_SIZE, 1.5);
  const noteWidth = FRAME.w - 8;
  const layoutNote = note => {
    const words = pdfSafe(note.text).split(' ');
    const label = note.label ? `${pdfSafe(note.label)}: ` : '';
    const lines = [];
    let current = { label, words: [] };
    let used = label ? paint.width(label, NOTE_SIZE, 'bold') : 0;
    const space = paint.width(' ', NOTE_SIZE);
    words.forEach(word => {
      const w = paint.width(word, NOTE_SIZE);
      const extra = current.words.length ? space + w : w;
      if (used + extra > noteWidth && (current.words.length || current.label)) {
        lines.push(current);
        current = { label: '', words: [word] };
        used = w;
      } else {
        current.words.push(word);
        used += extra;
      }
    });
    lines.push(current);
    return lines;
  };
  const noteLines = notes.flatMap(layoutNote);
  const notesHeight = 2 + noteLines.length * NOTE_STEP + 2.2;
  const choiceVisible = options.length > 1;
  const SIGN_TEXT = 8;
  const SIGN_COL = (FRAME.w - 20 - 14) / 2;
  // Nome em caixa alta sob a linha de assinatura: a letra diminui até 6,8 pt
  // e, se ainda não couber, o nome quebra em duas linhas.
  const signName = name => {
    const upperName = pdfSafe(name).toUpperCase();
    const spacingOf = size => 0.04 * size * PT;
    let size = SIGN_TEXT;
    while (
      size > 6.8 &&
      paint.width(upperName, size, 'bold', spacingOf(size)) > SIGN_COL
    ) {
      size -= 0.2;
    }
    if (paint.width(upperName, size, 'bold', spacingOf(size)) <= SIGN_COL) {
      return { size, spacing: spacingOf(size), lines: [upperName] };
    }
    const lines = paint.wrap(upperName, size, 'bold', SIGN_COL - 2);
    return {
      size,
      spacing: 0,
      lines:
        lines.length > 2
          ? [
              lines[0],
              clip(lines.slice(1).join(' '), SIGN_COL - 2, size, 'bold'),
            ]
          : lines,
    };
  };
  const signParties = [
    {
      ...signName(ROTTA_COMPANY.legalName),
      role: `Contratada | CNPJ ${ROTTA_COMPANY.cnpj}`,
    },
    { ...signName(data.client), role: 'Contratante' },
  ];
  const nameLines = Math.max(...signParties.map(party => party.lines.length));
  const signHeight =
    11 +
    1.6 +
    (nameLines + 1) * lineHeight(SIGN_TEXT) +
    3 +
    (choiceVisible ? 3.4 + 3 + 1 : 0);
  const closingHeight = BAR_HEIGHT + notesHeight + signHeight;

  // Observações longas continuam na página seguinte.
  const NOTES_TAIL = 2.2;
  const drawNotes = () => {
    if (!fits(BAR_HEIGHT + 2 + NOTE_STEP + NOTES_TAIL)) newPage();
    drawBar('Observações');
    y += 2;
    noteLines.forEach(line => {
      if (!fits(NOTE_STEP + NOTES_TAIL)) {
        newPage();
        drawBar('Observações (continuação)');
        y += 2;
      }
      const baseline = y + NOTE_STEP / 2 + capHeight(NOTE_SIZE) / 2;
      let x = FRAME.x + 4;
      if (line.label) {
        paint.text(line.label, x, baseline, {
          size: NOTE_SIZE,
          style: 'bold',
          color: COLOR.navy,
        });
        x += paint.width(line.label, NOTE_SIZE, 'bold');
      }
      paint.text(line.words.join(' '), x, baseline, { size: NOTE_SIZE });
      y += NOTE_STEP;
    });
    y += NOTES_TAIL;
    paint.hline(FRAME.x, FRAME_RIGHT, y, LINE.rule);
  };

  // Página única: assinaturas no pé da moldura, como no talão. Com mais
  // páginas, logo depois das observações, sem um vão no meio da folha.
  const drawSignature = () => {
    let top = (continuationPages === 0 ? FRAME_BOTTOM - signHeight : y) + 11;
    const step = lineHeight(SIGN_TEXT);
    signParties.forEach((party, index) => {
      const left = FRAME.x + 10 + index * (SIGN_COL + 14);
      const center = left + SIGN_COL / 2;
      paint.hline(left, left + SIGN_COL, top, LINE.sign);
      const first = top + 1.6 + step / 2 + capHeight(SIGN_TEXT) / 2;
      party.lines.forEach((line, lineIndex) => {
        paint.text(line, center, first + lineIndex * step, {
          size: party.size,
          style: 'bold',
          color: COLOR.navy,
          align: 'center',
          spacing: party.spacing,
        });
      });
      paint.text(party.role, center, first + party.lines.length * step, {
        size: SIGN_TEXT,
        color: COLOR.muted,
        align: 'center',
      });
    });
    if (!choiceVisible) return;
    top += 1.6 + (nameLines + 1) * step + 3 + 1;
    const size = 8.2;
    const square = 3.4;
    const label = 'Opção escolhida:';
    const entries = options.map(
      (option, index) => `Opção ${option.number || index + 1}`
    );
    const gap = 7;
    const total =
      paint.width(label, size, 'bold') +
      entries.reduce(
        (sum, entry) => sum + gap + square + 1.5 + paint.width(entry, size),
        0
      );
    let x = FRAME.x + FRAME.w / 2 - total / 2;
    const baseline = top + square / 2 + capHeight(size) / 2;
    paint.text(label, x, baseline, { size, style: 'bold', color: COLOR.navy });
    x += paint.width(label, size, 'bold');
    entries.forEach(entry => {
      x += gap;
      doc.setLineWidth(LINE.box);
      paint.stroke(COLOR.navy);
      doc.rect(x, top, square, square, 'S');
      x += square + 1.5;
      paint.text(entry, x, baseline, { size, color: COLOR.navy });
      x += paint.width(entry, size);
    });
  };

  const drawInventory = () => {
    const columns = [ITEM_WIDTH, FRAME.w - ITEM_WIDTH - 22, 22];
    const head = () =>
      row([
        headCell('Item', columns[0]),
        headCell('Discriminação', columns[1]),
        headCell('Quant.', columns[2]),
      ]);
    const itemRow = (item, index) => [
      {
        text: item ? String(index + 1) : '',
        w: columns[0],
        align: 'center',
        color: COLOR.muted,
      },
      { text: item ? item.name : '', w: columns[1] },
      {
        text: item ? pad2(item.qty) : '',
        w: columns[2],
        align: 'center',
        style: 'bold',
        color: COLOR.navy,
      },
    ];
    const totalHeight = rowHeight([{ text: 'x', w: 50 }]);
    const watermark = (top, bottom) => {
      const space = bottom - top;
      if (space < 18) return;
      const widthMm = Math.min(
        62,
        (space * 0.9 * QUOTE_ASSET_SIZES.mark.w) / QUOTE_ASSET_SIZES.mark.h
      );
      const heightMm =
        (widthMm * QUOTE_ASSET_SIZES.mark.h) / QUOTE_ASSET_SIZES.mark.w;
      doc.setGState(new doc.GState({ opacity: 0.07 }));
      paint.image(
        'mark',
        assets.mark,
        FRAME.x + FRAME.w / 2 - widthMm / 2,
        top + space / 2 - heightMm / 2,
        widthMm,
        heightMm
      );
      doc.setGState(new doc.GState({ opacity: 1 }));
    };

    const firstRow = rowHeight(itemRow(data.items[0], 0));
    if (!fits(BAR_HEIGHT + totalHeight + firstRow)) newPage();
    drawBar('Inventário');
    head();
    let segmentTop = y;
    data.items.forEach((item, index) => {
      const cells = itemRow(item, index);
      const isLast = index === data.items.length - 1;
      const height = rowHeight(cells);
      if (!fits(height + (isLast ? totalHeight : 0))) {
        watermark(segmentTop, y);
        newPage();
        drawBar('Inventário (continuação)');
        head();
        segmentTop = y;
      }
      row(cells);
    });

    // Em uma página só, linhas em branco completam o talão até as
    // observações, como nos modelos impressos.
    if (continuationPages === 0) {
      const blankHeight = rowHeight(itemRow(null, 0));
      const room = FRAME_BOTTOM - y - totalHeight - closingHeight;
      const blanks = Math.max(0, Math.floor(room / blankHeight));
      for (let index = 0; index < blanks; index += 1) row(itemRow(null, 0));
    }
    watermark(segmentTop, y);

    const volumes = data.items.reduce((sum, item) => sum + item.qty, 0);
    row([
      {
        text: 'Total de volumes',
        w: columns[0] + columns[1],
        style: 'bold',
        color: COLOR.navy,
        fill: COLOR.label,
      },
      {
        text: data.items.length ? String(volumes) : '—',
        w: columns[2],
        align: 'center',
        style: 'bold',
        color: COLOR.navy,
        fill: COLOR.label,
      },
    ]);
  };

  // --- Montagem ---
  drawHeader();
  drawClient();
  drawRoute();
  drawOptions();
  drawServices();
  drawInventory();
  // Observações e assinaturas ficam juntas quando cabem numa página; se as
  // observações forem maiores que uma folha, elas continuam onde estão.
  const pageRoom = FRAME.h - 15;
  if (closingHeight <= pageRoom && !fits(closingHeight)) newPage();
  drawNotes();
  if (!fits(signHeight)) newPage();
  drawSignature();

  // Moldura e rodapé em todas as páginas.
  const pages = doc.getNumberOfPages();
  for (let page = 1; page <= pages; page += 1) {
    doc.setPage(page);
    doc.setLineWidth(LINE.frame);
    paint.stroke(COLOR.navy);
    doc.rect(
      FRAME.x + LINE.frame / 2,
      FRAME.y + LINE.frame / 2,
      FRAME.w - LINE.frame,
      FRAME.h - LINE.frame,
      'S'
    );
    const baseline =
      FRAME_BOTTOM + 1.8 + lineHeight(7.4) / 2 + capHeight(7.4) / 2;
    paint.text(
      `${ROTTA_COMPANY.legalName} | CNPJ ${ROTTA_COMPANY.cnpj}`,
      FRAME.x + 1,
      baseline,
      {
        size: 7.4,
        color: COLOR.muted,
      }
    );
    paint.text(
      pages > 1
        ? `${ROTTA_COMPANY.site} | Página ${page} de ${pages}`
        : `${ROTTA_COMPANY.site} | ${ROTTA_COMPANY.instagram}`,
      FRAME_RIGHT - 1,
      baseline,
      { size: 7.4, color: COLOR.muted, align: 'right' }
    );
  }
  doc.setPage(pages);

  return {
    doc,
    number,
    fileName: quoteFileName(data),
    pages,
    issuedAt,
    validUntil,
  };
};
