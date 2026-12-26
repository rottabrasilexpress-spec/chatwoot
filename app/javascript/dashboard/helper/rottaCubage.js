// The cubage shown in the move profile: the calculator's number against the
// one of "Recalcular" (server: RottaHub::CubageCheck). The biggest one wins, so
// the truck is never chosen short, and a check only counts for the same list.
export const listKey = text =>
  String(text || '')
    .normalize('NFKC')
    .toLowerCase()
    .replace(/[^\p{L}\p{N}]+/gu, ' ')
    .trim();

// The calculator charges by bracket of cubage: km x rate x 1.35. Inside the same
// bracket more volume costs the same, so there is nothing to warn about.
const RATES = [
  [7, 1.5],
  [12, 2],
  [18, 2.5],
  [25, 2.75],
  [30, 3],
  [35, 3.5],
  [Infinity, 5.5],
];
const KM_FACTOR = 1.35;
const rateFor = m3 => RATES.find(([limit]) => m3 <= limit)[1];

// After "Recalcular" gave more volume: { extra } when the quote was priced in a
// cheaper bracket. `extra` is what the table would add to the transport, null
// when the quote has no distance. Null when the price already covers it.
export const lowPriceAlert = ({ view, quote, charged }) => {
  const priced = Number(quote?.priced_cubage) || Number(quote?.cubage) || 0;
  if (!view?.fromCheck || !priced) return null;
  const more = rateFor(view.measured) - rateFor(priced);
  if (more <= 0) return null;

  const extra = (Number(quote.km) || 0) * KM_FACTOR * more;
  if (!extra) return { extra: null };
  // The team may have charged more than the quote on purpose.
  const [base] = [quote.with_services, quote.transport_only]
    .map(Number)
    .filter(value => value > 0)
    .sort((a, b) => Math.abs(charged - a) - Math.abs(charged - b));
  if (charged && base && charged - base >= extra) return null;
  return { extra };
};

const rowsOf = rows => (rows || []).filter(row => row && row.name);

export const cubageView = ({ quote, check, items }) => {
  const calculated = Number(quote?.cubage) || 0;
  const measured = Number(check?.m3) || 0;
  const valid = measured > 0 && check.list_key === listKey(items);
  const fromCheck = valid && measured > calculated;
  if (!calculated && !valid) return null;

  const quoteRows = rowsOf(quote?.item_cubage);
  return {
    m3: fromCheck ? measured : calculated,
    vehicle: (fromCheck ? check.vehicle : quote?.vehicle) || '',
    fromCheck,
    // What the other count gave, to compare: null while there is only one.
    calculated: calculated || null,
    measured: valid ? measured : null,
    // The list changed after the last check, so it no longer says anything.
    outdated: measured > 0 && !valid,
    rows:
      fromCheck || (valid && !quoteRows.length)
        ? rowsOf(check.items)
        : quoteRows,
  };
};
