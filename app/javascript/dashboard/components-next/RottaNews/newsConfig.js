// "Novidades": the guided tour everybody has to finish after an update.
//
// For each update that people will notice:
//   1. rewrite release.js with the steps of that update (it replaces the last one);
//   2. change RELEASE_ID here.
// Nothing else is downloaded once the person has finished: the tour and its
// steps are only loaded while there is something new for them.
export const RELEASE_ID = '2026-12-23-calendario';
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

export const hasNews = uiSettings => uiSettings?.[NEWS_KEY] !== RELEASE_ID;

// Refreshing the page goes on from the same step.
export const savedStep = total => {
  const [id, step] = String(read(STEP_KEY) || '').split('|');
  const index = Number(step);
  return id === RELEASE_ID && index > 0 && index < total ? index : 0;
};
export const saveStep = index => remember(STEP_KEY, `${RELEASE_ID}|${index}`);
