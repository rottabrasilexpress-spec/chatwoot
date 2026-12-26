const STORAGE_KEY = 'rotta_stale_tab_reload';
const PAUSE_BETWEEN_RELOADS = 10 * 60 * 1000;
// ReplyBox saves the draft half a second after the last key.
const DRAFT_SAVE_TIME = 800;

// Each browser words a file that did not arrive in its own way.
const MISSING_FILE =
  /dynamically imported module|importing a module script failed|unable to preload css/i;

// Answers true once per pause. Where it cannot be remembered, never: without
// the note, a file that keeps failing would reload the page for ever.
const mayReload = () => {
  try {
    const last = Number(window.sessionStorage.getItem(STORAGE_KEY)) || 0;
    if (Date.now() - last < PAUSE_BETWEEN_RELOADS) return false;
    window.sessionStorage.setItem(STORAGE_KEY, String(Date.now()));
    return true;
  } catch {
    return false;
  }
};

/**
 * A tab left open for days asks for screens of a version no longer on the
 * server. Opens the wanted screen again, from the current version, once.
 * Only when changing screens: the person has already left the previous one.
 *
 * @param {Object} router - a vue-router instance
 */
export const reloadStaleTab = router => {
  router.onError((error, to) => {
    if (!MISSING_FILE.test(error?.message || '')) return;
    if (navigator.onLine === false || !mayReload()) return;
    setTimeout(() => window.location.assign(to.fullPath), DRAFT_SAVE_TIME);
  });
};
