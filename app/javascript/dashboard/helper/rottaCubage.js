// The cubage shown in the move profile: the calculator's number against the
// one of "Recalcular" (server: RottaHub::CubageCheck). The biggest one wins, so
// the truck is never chosen short, and a check only counts for the same list.
export const listKey = text =>
  String(text || '')
    .normalize('NFKC')
    .toLowerCase()
    .replace(/[^\p{L}\p{N}]+/gu, ' ')
    .trim();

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
