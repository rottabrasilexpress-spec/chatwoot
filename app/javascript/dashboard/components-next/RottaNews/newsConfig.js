// "Novidades": what everybody has to read after an update, be it something new
// (a guided tour) or only a fix (one or two cards), in the words of who uses it.
//
// For each update:
//   1. add its id here, always starting with the date: they are read in order;
//   2. add its steps to release.js under the same id;
//   3. take out the ones everybody has already finished.
// Who missed two updates sees both. Nothing else is downloaded once the person
// has finished: the steps are only loaded while there is something new.
export const RELEASES = [
  '2026-12-23-calendario',
  '2026-12-24-ajustes',
  '2026-12-24-relatos',
  '2026-12-24-vencimento',
  '2026-12-24-voz-da-isabela',
  '2026-12-24b-alerta',
  '2026-12-24e-avisos',
  '2026-12-24f-orcamentos',
  '2026-12-24g-mudanca-futura',
];
export const LAST_RELEASE = RELEASES[RELEASES.length - 1];
export const NEWS_KEY = 'rotta_news_seen';
export const STEP_KEY = 'rotta_news_step';

const read = key => {
  try {
    return window.localStorage.getItem(key);
  } catch {
    return null;
  }
};
export const remember = (key, value) => {
  try {
    if (value === null) window.localStorage.removeItem(key);
    else window.localStorage.setItem(key, value);
  } catch {
    // Without it, the settings saved on the server are enough.
  }
};

// The updates this person has not finished yet, the oldest first.
export const pendingReleases = uiSettings => {
  const seen = String(uiSettings?.[NEWS_KEY] || '');
  return RELEASES.filter(id => id > seen);
};
export const hasNews = uiSettings => pendingReleases(uiSettings).length > 0;

// Refreshing the page goes on from the same step, even when another update
// arrived meanwhile: it comes after what the person was reading.
export const savedStep = (first, total) => {
  const [id, step] = String(read(STEP_KEY) || '').split('|');
  const index = Number(step);
  return id === first && index > 0 && index < total ? index : 0;
};
export const saveStep = (first, index) =>
  remember(STEP_KEY, `${first}|${index}`);
