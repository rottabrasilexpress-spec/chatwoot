import { computed, onMounted, onUnmounted, shallowRef, watch } from 'vue';
import api from 'dashboard/api/rottaCalendar';
import { pickupRevision } from 'dashboard/composables/useRottaPickupDialog';
import { shortPlace } from 'dashboard/helper/rottaRoute';

const REFRESH_MS = 5 * 60 * 1000;
const EMPTY = { waiting: 0, rows: [], day: '' };

// Helpers and fitters still to be hired for the next days. The sidebar number and the
// pop-up read the same answer, asked once for both.
const alerts = shallowRef(EMPTY);
const screens = new Set();
let timer;
let soon;
let account = null;

const refresh = async () => {
  if (document.hidden || !account) return;
  const asked = account;
  try {
    const { data } = await api.alerts();
    if (asked !== account) return;
    alerts.value = {
      ...data,
      rows: data.rows.map(row => ({ ...row, city: shortPlace(row.city) })),
    };
  } catch {
    // The next round tries again; what is on screen stays.
  }
};
const refreshSoon = () => {
  window.clearTimeout(soon);
  soon = window.setTimeout(refresh, 800);
};

const start = () => {
  timer = window.setInterval(refresh, REFRESH_MS);
  window.addEventListener('focus', refreshSoon);
  document.addEventListener('visibilitychange', refreshSoon);
};
const stop = () => {
  window.clearInterval(timer);
  window.clearTimeout(soon);
  window.removeEventListener('focus', refreshSoon);
  document.removeEventListener('visibilitychange', refreshSoon);
};

const without = item => {
  const rows = alerts.value.rows.filter(
    row =>
      row.id !== item.id || row.place !== item.place || row.role !== item.role
  );
  return { ...alerts.value, rows };
};

export const useRottaCalendarAlerts = accountId => {
  const screen = Symbol('calendar-alerts');
  watch(
    accountId,
    id => {
      if (!id || id === account) return;
      account = id;
      alerts.value = EMPTY;
      refreshSoon();
    },
    { immediate: true }
  );
  watch(pickupRevision, refreshSoon);
  onMounted(() => {
    if (!screens.size) start();
    screens.add(screen);
  });
  onUnmounted(() => {
    screens.delete(screen);
    if (!screens.size) stop();
  });

  return {
    waiting: computed(() => alerts.value.waiting),
    rows: computed(() => alerts.value.rows),
    refresh,
    hire: async (row, hired = true) => {
      const { data } = await api.crew(row.id, row, hired);
      return data.move;
    },
    forget: row => {
      alerts.value = without(row);
    },
    later: async rows => {
      await api.later(rows);
      rows.forEach(row => {
        alerts.value = without(row);
      });
    },
  };
};
