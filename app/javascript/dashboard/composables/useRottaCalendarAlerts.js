import { computed, onMounted, onUnmounted, shallowRef, watch } from 'vue';
import api from 'dashboard/api/rottaCalendar';
import { hubUpdates } from 'dashboard/composables/useRottaHubUpdates';
import { pickupRevision } from 'dashboard/composables/useRottaPickupDialog';
import { shortPlace } from 'dashboard/helper/rottaRoute';

const REFRESH_MS = 5 * 60 * 1000;
// Coming back to the tab fires focus and visibility, many times an hour.
const RETURN_FRESH_MS = 15 * 1000;
const EMPTY = { waiting: 0, rows: [], finish: [], signatures: [], day: '' };

export const crewKey = row => `${row.id}-${row.role}-${row.place}`;
export const signKey = row => `${row.id}-${row.doc}`;
const KEYS = { rows: crewKey, finish: row => `${row.id}`, signatures: signKey };

// What the team is asked on any screen: helpers and fitters still to be hired,
// moves ready for "Finalizados" and signatures still missing. The sidebar
// number and the notices read the same answer, asked once for all.
const alerts = shallowRef(EMPTY);
// Rows just answered: they stay on screen with "Desfazer" for some seconds,
// although the server does not send them any more.
const held = shallowRef([]);
const screens = new Set();
let timer;
let soon;
let account = null;
let loadedAt = 0;
// An answer given while the list was on its way makes that list old.
let answers = 0;

const refresh = async () => {
  if (document.hidden || !account) return;
  const asked = account;
  const before = answers;
  try {
    const { data } = await api.alerts();
    if (asked !== account) return;
    if (before !== answers) {
      // eslint-disable-next-line no-use-before-define
      refreshSoon();
      return;
    }
    loadedAt = Date.now();
    alerts.value = {
      ...EMPTY,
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

const onReturn = () => {
  if (document.hidden || Date.now() - loadedAt < RETURN_FRESH_MS) return;
  refreshSoon();
};

const start = () => {
  timer = window.setInterval(refresh, REFRESH_MS);
  window.addEventListener('focus', onReturn);
  document.addEventListener('visibilitychange', onReturn);
};
const stop = () => {
  window.clearInterval(timer);
  window.clearTimeout(soon);
  window.removeEventListener('focus', onReturn);
  document.removeEventListener('visibilitychange', onReturn);
};

const listed = list =>
  computed(() => {
    const keyOf = KEYS[list];
    const rows = [...alerts.value[list]];
    held.value
      .filter(item => item.list === list)
      .forEach(({ index, row }) => {
        const at = rows.findIndex(other => keyOf(other) === keyOf(row));
        if (at < 0) rows.splice(index, 0, row);
      });
    return rows;
  });
const lists = {
  rows: listed('rows'),
  finish: listed('finish'),
  signatures: listed('signatures'),
};
const hold = (list, row) => {
  const keyOf = KEYS[list];
  const index = lists[list].value.findIndex(
    other => keyOf(other) === keyOf(row)
  );
  held.value = [...held.value, { list, row, index: Math.max(index, 0) }];
};
const release = (list, row) => {
  held.value = held.value.filter(
    item => item.list !== list || KEYS[list](item.row) !== KEYS[list](row)
  );
};
// Taken back: it is a question again, in the same place.
const restore = (list, row) => {
  alerts.value = { ...alerts.value, [list]: lists[list].value };
  release(list, row);
};
const drop = (list, row) => {
  release(list, row);
  alerts.value = {
    ...alerts.value,
    [list]: alerts.value[list].filter(
      other => KEYS[list](other) !== KEYS[list](row)
    ),
  };
};

// A finished client is not asked to sign any more: the row leaves at once.
const dropSignatures = id => {
  alerts.value = {
    ...alerts.value,
    signatures: alerts.value.signatures.filter(row => row.id !== id),
  };
};

export const useRottaCalendarAlerts = accountId => {
  const screen = Symbol('calendar-alerts');
  watch(
    accountId,
    id => {
      if (!id || id === account) return;
      account = id;
      loadedAt = 0;
      alerts.value = EMPTY;
      held.value = [];
      refreshSoon();
    },
    { immediate: true }
  );
  // A signature or a payment that lands may finish a move.
  watch([pickupRevision, hubUpdates], refreshSoon);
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
    // The server already answered: an empty list means nobody, not "not yet".
    loaded: computed(() => Boolean(alerts.value.day)),
    ...lists,
    refresh,
    hire: async (row, hired = true) => {
      const { data } = await api.crew(row.id, row, hired);
      answers += 1;
      if (hired) hold('rows', row);
      else restore('rows', row);
      return data.move;
    },
    finishMove: async (row, finished = true) => {
      await api.finish(row.id, finished);
      if (finished) {
        hold('finish', row);
        dropSignatures(row.id);
      } else {
        drop('finish', row);
        refreshSoon();
      }
    },
    // "Parar de cobrar": it stays a moment on screen, with "Desfazer".
    stopSignature: async (row, stopped = true) => {
      await api.signature(row.id, row, stopped);
      answers += 1;
      if (stopped) hold('signatures', row);
      else restore('signatures', row);
    },
    // What was just sent stays on screen for a moment, saying so.
    keepSignature: row => hold('signatures', row),
    forgetSignature: row => drop('signatures', row),
    forget: row => drop('rows', row),
    forgetMove: row => drop('finish', row),
    later: async rows => {
      await api.later(rows);
      answers += 1;
      rows.forEach(row => drop('rows', row));
    },
    // "Lembrar depois": quiet for this person for some hours.
    quiet: async (list, row) => {
      const kind = list === 'finish' ? 'finish' : row.doc;
      await api.quiet([{ id: row.id, kind, level: row.level }]);
      answers += 1;
      drop(list, row);
    },
  };
};
