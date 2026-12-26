const START_DELAY = 1000;
const IDLE_TIMEOUT = 5000;

const whenIdle = callback => {
  if (typeof window.requestIdleCallback === 'function') {
    window.requestIdleCallback(callback, { timeout: IDLE_TIMEOUT });
  } else {
    setTimeout(callback, 200);
  }
};

/**
 * Brings in, one at a time and only while the page is idle, the parts left out
 * of the first load, so that the first click on them does not wait.
 *
 * @param {Array<Function>} loaders - functions that return an import()
 */
export const preloadWhenIdle = loaders => {
  // The person asked the browser to spend less data: load on click only.
  if (navigator.connection?.saveData) return;

  const queue = [...new Set(loaders)];
  const next = () => {
    const load = queue.shift();
    if (!load) return;
    // A failure here is harmless: the click tries again and reports it.
    load()
      .catch(() => {})
      .finally(() => whenIdle(next));
  };
  setTimeout(() => whenIdle(next), START_DELAY);
};

// Only what the team opens every day: reading the settings and reports screens
// too would keep a weak computer busy for nothing. The help center must stay out:
// its editor changes the height of the reply box.
const DAILY =
  /^(contacts_dashboard_index|search|rotta_(calendar|gmail|route_map|follow_up|upcoming_pickups))$/;

/**
 * The daily screens a router still has to fetch.
 *
 * @param {Object} router - a vue-router instance
 * @returns {Array<Function>}
 */
export const lazyScreens = router =>
  router
    .getRoutes()
    .filter(route => DAILY.test(String(route.name || '')))
    .flatMap(route => Object.values(route.components || {}))
    .filter(component => typeof component === 'function');
