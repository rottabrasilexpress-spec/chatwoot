import { computed, onMounted, onUnmounted, reactive, unref } from 'vue';
import rottaFollowUpAPI from 'dashboard/api/rottaFollowUp';

// The server caches the alert snapshot for 60s, so a 2 minute poll keeps the
// banner current without adding pressure to n8n or Uazapi.
export const ALERTS_POLL_INTERVAL_MS = 2 * 60 * 1000;

const state = reactive({ alerts: [] });
let subscribers = 0;
let timer = null;
let inFlight = null;
let loadedAt = 0;
// The server keeps the same answer for this long.
const SERVER_CACHE_MS = 60 * 1000;

export const normalizeAlerts = data =>
  Array.isArray(data?.alerts)
    ? data.alerts.filter(alert => alert?.key && alert?.message)
    : [];

export const alertsSignature = alerts =>
  alerts.map(alert => `${alert.key}:${alert.count ?? ''}`).join('|');

export const refreshRottaFollowUpAlerts = () => {
  if (inFlight) return inFlight;
  inFlight = rottaFollowUpAPI
    .create({ action: 'alerts' })
    .then(({ data }) => {
      state.alerts = normalizeAlerts(data);
      loadedAt = Date.now();
    })
    .catch(() => {
      // Keep the last known state; a transient failure must not hide or
      // invent alerts.
    })
    .finally(() => {
      inFlight = null;
    });
  return inFlight;
};

const tick = () => {
  if (typeof document !== 'undefined' && document.hidden) return;
  refreshRottaFollowUpAlerts();
};

const onVisibilityChange = () => {
  if (document.hidden || Date.now() - loadedAt < SERVER_CACHE_MS) return;
  refreshRottaFollowUpAlerts();
};

const start = () => {
  subscribers += 1;
  if (subscribers > 1) return;
  refreshRottaFollowUpAlerts();
  timer = setInterval(tick, ALERTS_POLL_INTERVAL_MS);
  document.addEventListener('visibilitychange', onVisibilityChange);
};

const stop = () => {
  subscribers = Math.max(0, subscribers - 1);
  if (subscribers > 0) return;
  clearInterval(timer);
  timer = null;
  document.removeEventListener('visibilitychange', onVisibilityChange);
};

// Banner and sidebar share one poller: whoever mounts first starts it and the
// last one to unmount stops it.
export function useRottaFollowUpAlerts({ enabled = true } = {}) {
  let subscribed = false;
  onMounted(() => {
    if (!unref(enabled)) return;
    subscribed = true;
    start();
  });
  onUnmounted(() => {
    if (subscribed) stop();
  });

  const alerts = computed(() => state.alerts);
  const alertCount = computed(() =>
    state.alerts.reduce((total, alert) => total + (alert.count || 1), 0)
  );

  return { alerts, alertCount, refresh: refreshRottaFollowUpAlerts };
}

export const resetRottaFollowUpAlertsForTests = () => {
  state.alerts = [];
  subscribers = 0;
  clearInterval(timer);
  timer = null;
  inFlight = null;
  loadedAt = 0;
};
