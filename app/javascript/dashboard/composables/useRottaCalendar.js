import { computed, onMounted, onUnmounted, ref, shallowRef, watch } from 'vue';
import api from 'dashboard/api/rottaCalendar';
import { pickupRevision } from 'dashboard/composables/useRottaPickupDialog';
import { tidyMove } from 'dashboard/helper/rottaCalendar';

const REFRESH_MS = 5 * 60 * 1000;

export const calendarError = error =>
  error?.response?.data?.error ||
  error?.response?.data?.message ||
  // What a job answered: already in the team's words.
  (error?.isJob && error.message) ||
  'Não deu para salvar agora. Confira a internet e tente de novo.';

// The moves on the calendar screen. Loads the period on screen with some room
// around it, and stays right when anybody changes a date.
export const useRottaCalendar = () => {
  const moves = shallowRef([]);
  const loading = ref(false);
  const ready = ref(false);
  const failed = ref(false);
  let period = null;
  let revision = 0;
  let timer;
  let soon;

  const load = async () => {
    if (!period) return;
    const { from, to } = period;
    const started = revision;
    loading.value = true;
    try {
      const { data } = await api.moves(from, to);
      if (period.from !== from || period.to !== to) return;
      // A change saved meanwhile would be shown as undone: read again.
      if (revision !== started) {
        load();
        return;
      }
      moves.value = data.moves.map(tidyMove);
      ready.value = true;
      failed.value = false;
    } catch {
      failed.value = true;
    } finally {
      loading.value = false;
    }
  };

  const show = (from, to) => {
    if (period && period.from <= from && period.to >= to) return;
    period = { from, to };
    load();
  };

  const replace = answer => {
    if (!answer) return;
    const move = tidyMove(answer);
    revision += 1;
    const known = moves.value.some(({ id }) => id === move.id);
    moves.value = known
      ? moves.value.map(item => (item.id === move.id ? move : item))
      : [...moves.value, move];
  };

  // Runs one of the calls that answer with the move, and shows it at once.
  const change = async request => {
    const { data } = await request;
    replace(data.move);
    return data;
  };

  const wake = () => {
    if (!document.hidden) load();
  };
  watch(pickupRevision, () => {
    window.clearTimeout(soon);
    soon = window.setTimeout(load, 500);
  });
  onMounted(() => {
    timer = window.setInterval(wake, REFRESH_MS);
    window.addEventListener('focus', wake);
  });
  onUnmounted(() => {
    window.clearInterval(timer);
    window.clearTimeout(soon);
    window.removeEventListener('focus', wake);
  });

  const byId = computed(
    () => new Map(moves.value.map(move => [move.id, move]))
  );

  return { moves, byId, loading, ready, failed, show, load, change };
};
