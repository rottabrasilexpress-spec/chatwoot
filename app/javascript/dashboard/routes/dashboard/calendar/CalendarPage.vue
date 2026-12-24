<script setup>
import {
  computed,
  nextTick,
  provide,
  reactive,
  ref,
  shallowRef,
  watch,
} from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useElementSize, useEventListener } from '@vueuse/core';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import AgendaView from 'dashboard/components-next/RottaCalendar/AgendaView.vue';
import DayPanel from 'dashboard/components-next/RottaCalendar/DayPanel.vue';
import MonthView from 'dashboard/components-next/RottaCalendar/MonthView.vue';
import MoveDetails from 'dashboard/components-next/RottaCalendar/MoveDetails.vue';
import TripsView from 'dashboard/components-next/RottaCalendar/TripsView.vue';
import { CALENDAR } from 'dashboard/components-next/RottaCalendar/actions';
import api from 'dashboard/api/rottaCalendar';
import { useAlert } from 'dashboard/composables';
import {
  calendarError,
  useRottaCalendar,
} from 'dashboard/composables/useRottaCalendar';
import { useRottaToday } from 'dashboard/composables/useRottaToday';
import {
  FILTERS,
  KINDS,
  addDays,
  countsFor,
  dateRange,
  diffDays,
  eventsOf,
  lastDay,
  longDay,
  monthOf,
  monthTitle,
  monthWeeks,
  movedDates,
  oldestKept,
  searchMoves,
  shiftMonth,
  shownDates,
  tripStatus,
} from 'dashboard/helper/rottaCalendar';
import 'dashboard/components-next/RottaPayments/tokens.css';
import 'dashboard/components-next/RottaCalendar/calendar.css';

const VIEW_KEY = 'rotta.calendar.view';
const SIDEBAR_WIDTH = 200;
const VIEWS = [
  { key: 'month', name: 'Mês' },
  { key: 'trips', name: 'Viagens' },
  { key: 'list', name: 'Lista' },
];
const CHIPS = [
  { key: 'pickup', name: 'Coletas a fazer', icon: KINDS.pickup.icon },
  { key: 'delivery', name: 'Entregas a fazer', icon: KINDS.delivery.icon },
  { key: 'crew', name: 'Falta contratar', icon: 'i-lucide-user-round-plus' },
  { key: 'dates', name: 'Para conferir', icon: 'i-lucide-calendar-search' },
  { key: 'done', name: 'Concluídas', icon: 'i-lucide-x' },
];

const route = useRoute();
const router = useRouter();
const today = useRottaToday();
const { moves, byId, loading, ready, failed, show, load, change } =
  useRottaCalendar();

// ---- Size: details beside the calendar, over it, or in a sheet.
const root = ref(null);
const { width: measured } = useElementSize(root);
// Before the first measure: the window without the sidebar.
const width = computed(
  () =>
    measured.value ||
    window.innerWidth - (window.innerWidth < 768 ? 0 : SIDEBAR_WIDTH)
);
const layout = computed(() => {
  if (width.value < 640) return 'compact';
  return width.value < 1060 ? 'medium' : 'wide';
});

// ---- What is on screen.
const savedView = window.localStorage.getItem(VIEW_KEY);
const view = ref(
  VIEWS.some(({ key }) => key === savedView) ? savedView : 'month'
);
const month = ref(monthOf(today.value));
const day = ref(today.value);
const selectedId = ref(null);
const edit = ref('');
const sideOpen = ref(false);
const filter = ref('');
const title = computed(() => monthTitle(month.value));
const hasLeft = computed(() => `${month.value}-01` < oldestKept(today.value));

watch(view, value => window.localStorage.setItem(VIEW_KEY, value));
// The next weeks are always loaded, whatever month is open, for the list of
// what waits for the team.
watch(
  month,
  value => {
    const weeks = monthWeeks(value);
    const first = weeks[0][0];
    const last = weeks[weeks.length - 1][6];
    const near = [addDays(today.value, -45), addDays(today.value, 90)];
    const from = first < near[0] ? addDays(first, -31) : near[0];
    const to = last > near[1] ? addDays(last, 31) : near[1];
    if (diffDays(from, to) < 400) show(from, to);
    else show(first, last);
  },
  { immediate: true }
);

const events = computed(() => moves.value.flatMap(eventsOf));
const counts = computed(() =>
  countsFor(
    events.value,
    `${month.value}-01`,
    lastDay(month.value),
    today.value
  )
);
const matches = event =>
  !filter.value || FILTERS[filter.value](event, today.value);
const shownEvents = computed(() => events.value.filter(matches));
const shownMoves = computed(() => {
  if (!filter.value) return moves.value;
  const ids = new Set(shownEvents.value.map(({ id }) => id));
  return moves.value.filter(({ id }) => ids.has(id));
});
const isEmpty = computed(
  () =>
    ready.value &&
    !shownEvents.value.some(
      ({ first, last }) =>
        first <= lastDay(month.value) && last >= `${month.value}-01`
    )
);
const selected = computed(() => byId.value.get(selectedId.value) || null);

// ---- Going around.
const side = ref(null);
let opener = null;
const openSide = async () => {
  if (layout.value === 'wide' || sideOpen.value) return;
  opener = document.activeElement;
  sideOpen.value = true;
  await nextTick();
  side.value?.focus({ preventScroll: true });
};
const closeSide = () => {
  sideOpen.value = false;
  if (layout.value !== 'wide') selectedId.value = null;
  edit.value = '';
  if (opener?.isConnected) opener.focus({ preventScroll: true });
  opener = null;
};
const goTo = value => {
  day.value = value;
  month.value = monthOf(value);
};
const open = (id, { edit: field = '' } = {}) => {
  selectedId.value = id;
  edit.value = field;
  if (side.value) side.value.scrollTop = 0;
  openSide();
};
const pickEvent = event => {
  const visible = event.first < `${month.value}-01` ? event.last : event.first;
  day.value = visible;
  open(event.id);
};
const pickDay = value => {
  if (monthOf(value) !== month.value) month.value = monthOf(value);
  day.value = value;
  selectedId.value = null;
  edit.value = '';
  if (layout.value === 'medium') openSide();
};
const shift = amount => {
  month.value = shiftMonth(month.value, amount);
  const same = month.value === monthOf(today.value);
  day.value = same ? today.value : `${month.value}-01`;
};
const goToday = () => {
  selectedId.value = null;
  goTo(today.value);
};
const back = () => {
  selectedId.value = null;
  edit.value = '';
};
watch(layout, value => {
  if (value === 'wide') sideOpen.value = false;
  else if (selectedId.value) openSide();
});

// "Ver no calendário", from the notices: ?cliente=7299.
const wanted = ref(null);
watch(
  () => route.query.cliente,
  id => {
    if (!id) return;
    wanted.value = Number(id);
    router.replace({ name: 'rotta_calendar', params: route.params });
  },
  { immediate: true }
);
watch(
  [wanted, byId],
  () => {
    const move = byId.value.get(wanted.value);
    if (!wanted.value || !ready.value) return;
    wanted.value = null;
    if (!move) {
      useAlert('Esse cliente não está mais no calendário.');
      return;
    }
    const next = [move.starts_on, move.delivery_on].find(
      date => date && date >= today.value
    );
    goTo(next || move.starts_on);
    open(move.id);
  },
  { immediate: true }
);

// ---- Search.
const query = ref('');
const searching = ref(false);
// On phones and tablets the field is behind a button.
const searchBox = ref(null);
const searchOpen = ref(false);
const toggleSearch = async () => {
  searchOpen.value = !searchOpen.value;
  query.value = '';
  await nextTick();
  if (searchOpen.value) searchBox.value?.focus();
};
const found = computed(() =>
  searchMoves(moves.value, query.value, today.value).slice(0, 7)
);
const pickFound = move => {
  query.value = '';
  searching.value = false;
  searchOpen.value = false;
  wanted.value = move.id;
};
const leaveSearch = event => {
  if (!event.currentTarget.contains(event.relatedTarget))
    searching.value = false;
};

// ---- Changes.
const busy = reactive({});
const run = async (key, request, message) => {
  if (busy[key]) return null;
  busy[key] = true;
  try {
    const data = await change(request());
    if (message) useAlert(message);
    return data;
  } catch (error) {
    useAlert(calendarError(error));
    load();
    return null;
  } finally {
    delete busy[key];
  }
};
const saveDates = (move, dates) =>
  run(
    `dates-${move.id}`,
    () => api.dates(move.id, dates, shownDates(move)),
    'Datas salvas.'
  );
const read = async move => {
  const data = await run(`read-${move.id}`, () => api.read(move.id));
  if (!data) return;
  useAlert(
    data.found
      ? 'Achei outro dia na conversa. Confira a sugestão.'
      : 'As datas batem com a conversa.'
  );
};
provide(CALENDAR, {
  today,
  open,
  read,
  saveDates,
  isBusy: key => Boolean(busy[key]),
  hire: (move, crew, hired) => {
    const who =
      crew.role === 'fitter' ? 'Montador marcado' : 'Ajudantes marcados';
    return run(
      `crew-${move.id}-${crew.role}-${crew.place}`,
      () => api.crew(move.id, crew, hired),
      hired
        ? `${who} como ${crew.role === 'fitter' ? 'contratado' : 'contratados'}.`
        : ''
    );
  },
  mark: (move, kind, done) =>
    run(
      `done-${move.id}-${kind}`,
      () => api.done(move.id, kind, done),
      done
        ? `${move.name}: marcado como ${KINDS[kind].done.toLowerCase()}.`
        : 'Pronto, voltou a ficar em aberto.'
    ),
  finish: move =>
    run(
      `finish-${move.id}`,
      () => api.finish(move.id, true),
      `${move.name} foi para Finalizados.`
    ),
  undo: (move, ids) =>
    run(
      `undo-${move.id}`,
      () => api.undo(move.id, ids),
      'Pronto, a data voltou a ser a de antes.'
    ),
  answer: (move, request, accept, as) => {
    const said =
      request.reason === 'feita'
        ? `Marcado como ${KINDS[request.kind].done.toLowerCase()}.`
        : 'Data mudada.';
    return run(
      `request-${move.id}-${request.kind}`,
      () => api.answer(move.id, request, accept, as),
      accept ? said : ''
    );
  },
});

// Dropping on another day only asks: nothing changes by accident.
const drop = shallowRef(null);
const dialog = ref(null);
const onDrop = async ({ event, day: target }) => {
  const dates = movedDates(event.move, event.kind, target);
  const { move, kind } = event;
  const loaded = dates.ends_on || dates.starts_on;
  drop.value = {
    move,
    kind,
    dates,
    impossible: Boolean(dates.delivery_on) && dates.delivery_on < loaded,
    from: dateRange(event.first, event.last, today.value),
    to:
      kind === 'pickup'
        ? dateRange(dates.starts_on, dates.ends_on, today.value)
        : dateRange(dates.delivery_on, null, today.value),
    delivery:
      kind === 'pickup' &&
      move.delivery_on &&
      dates.delivery_on !== move.delivery_on
        ? dateRange(dates.delivery_on, null, today.value)
        : '',
  };
  await nextTick();
  dialog.value?.showModal();
};
const closeDrop = () => {
  dialog.value?.close();
  drop.value = null;
};
const confirmDrop = async () => {
  const { move, dates } = drop.value;
  if (await saveDates(move, dates)) closeDrop();
};

useEventListener(document, 'keydown', event => {
  if (event.key === 'Escape' && sideOpen.value && !drop.value) closeSide();
});

// The sheet of the phone goes away with a pull, like on iOS.
const pull = ref(0);
let grab = null;
const startPull = event => {
  if (layout.value !== 'compact') return;
  grab = { y: event.clientY, at: event.timeStamp };
  event.currentTarget.setPointerCapture(event.pointerId);
};
const movePull = event => {
  if (grab) pull.value = Math.max(event.clientY - grab.y, 0);
};
const endPull = event => {
  if (!grab) return;
  const speed = pull.value / Math.max(event.timeStamp - grab.at, 1);
  if (pull.value > 110 || (pull.value > 24 && speed > 0.5)) closeSide();
  pull.value = 0;
  grab = null;
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <section
    ref="root"
    class="rotta-fin rotta-cal cal-page"
    :class="[`is-${layout}`, `shows-${view}`]"
  >
    <div class="cal-page__main">
      <header class="cal-top">
        <h1 aria-live="polite">
          {{ title.name }} <span>{{ title.year }}</span>
        </h1>
        <div class="cal-top__nav">
          <button type="button" aria-label="Mês anterior" @click="shift(-1)">
            <Icon icon="i-lucide-chevron-left" />
          </button>
          <button type="button" class="is-today" @click="goToday">Hoje</button>
          <button type="button" aria-label="Próximo mês" @click="shift(1)">
            <Icon icon="i-lucide-chevron-right" />
          </button>
          <button
            v-if="layout !== 'wide'"
            type="button"
            :aria-label="searchOpen ? 'Fechar a busca' : 'Buscar cliente'"
            :aria-expanded="searchOpen"
            @click="toggleSearch"
          >
            <Icon :icon="searchOpen ? 'i-lucide-x' : 'i-lucide-search'" />
          </button>
        </div>
        <div class="fin-segments cal-top__views" role="group" aria-label="Ver">
          <button
            v-for="item in VIEWS"
            :key="item.key"
            type="button"
            :class="{ 'is-on': view === item.key }"
            :aria-pressed="view === item.key"
            @click="view = item.key"
          >
            {{ item.name }}
          </button>
        </div>
        <div
          v-if="layout === 'wide' || searchOpen"
          class="cal-search"
          @focusout="leaveSearch"
        >
          <Icon icon="i-lucide-search" class="cal-search__icon" />
          <input
            ref="searchBox"
            v-model="query"
            type="search"
            class="fin-input"
            placeholder="Buscar cliente ou cidade"
            aria-label="Buscar cliente ou cidade"
            @focus="searching = true"
            @keydown.enter="found.length && pickFound(found[0])"
            @keydown.esc.stop="query = ''"
          />
          <ul v-if="searching && query.trim()" class="cal-search__list">
            <li v-for="move in found" :key="move.id">
              <button type="button" @click="pickFound(move)">
                <Avatar
                  :name="move.name"
                  :src="move.photo || ''"
                  :size="28"
                  rounded-full
                />
                <span>
                  <b>{{ move.name }}</b>
                  <small>{{ tripStatus(move, today).text }}</small>
                </span>
              </button>
            </li>
            <li v-if="!found.length" class="cal-search__none">
              Nenhum cliente fechado com esse nome por perto.
            </li>
          </ul>
        </div>
      </header>

      <div class="cal-filters" role="group" aria-label="Mostrar só">
        <button
          v-for="chip in CHIPS"
          :key="chip.key"
          type="button"
          :class="[
            `is-${chip.key}`,
            { 'is-on': filter === chip.key, 'is-zero': !counts[chip.key] },
          ]"
          :aria-pressed="filter === chip.key"
          @click="filter = filter === chip.key ? '' : chip.key"
        >
          <span class="cal-filters__icon"><Icon :icon="chip.icon" /></span>
          {{ chip.name }}
          <b>{{ counts[chip.key] }}</b>
          <Icon
            v-if="filter === chip.key"
            icon="i-lucide-x"
            class="cal-filters__clear"
          />
        </button>
      </div>

      <p v-if="hasLeft" class="cal-page__note">
        <Icon icon="i-lucide-history" />
        <span>
          Mudanças entregues há mais de 2 meses saem do calendário. A conversa e
          os documentos do cliente continuam guardados.
        </span>
      </p>

      <div class="cal-page__view" :aria-busy="loading">
        <span v-if="loading && !ready" class="cal-loading" aria-hidden="true" />
        <div v-if="failed && !ready" class="cal-page__state" role="alert">
          <p>Não deu para carregar o calendário. Confira a internet.</p>
          <button type="button" class="fin-btn is-main" @click="load">
            Tentar de novo
          </button>
        </div>
        <template v-else>
          <MonthView
            v-if="view === 'month'"
            :month="month"
            :events="shownEvents"
            :today="today"
            :selected-day="day"
            :selected-id="selectedId"
            :compact="layout === 'compact'"
            @day="pickDay"
            @event="pickEvent"
            @shift="shift"
            @drop="onDrop"
          />
          <DayPanel
            v-if="view === 'month' && layout === 'compact'"
            :day="day"
            :events="shownEvents"
            :moves="moves"
            class="cal-page__inline"
          />
          <div v-else-if="view !== 'month' && isEmpty" class="cal-page__state">
            <p>
              <template v-if="filter">
                Nada em {{ title.name.toLowerCase() }} com esse filtro.
              </template>
              <template v-else>
                Nenhuma mudança em {{ title.name.toLowerCase() }}. O cliente
                entra aqui quando recebe a etiqueta Clientes Fechados com a data
                da coleta.
              </template>
            </p>
            <button
              v-if="filter"
              type="button"
              class="fin-btn"
              @click="filter = ''"
            >
              Mostrar tudo
            </button>
          </div>
          <TripsView
            v-else-if="view === 'trips'"
            :month="month"
            :moves="shownMoves"
            :today="today"
            :selected-id="selectedId"
            :selected-day="day"
            :compact="layout === 'compact'"
            @move="open"
            @day="pickDay"
          />
          <AgendaView
            v-else-if="view === 'list'"
            :month="month"
            :events="shownEvents"
            :today="today"
            :selected-id="selectedId"
          />
        </template>
      </div>
    </div>

    <Transition name="cal-veil">
      <div
        v-if="layout !== 'wide' && sideOpen"
        class="cal-veil"
        @click="closeSide"
      />
    </Transition>
    <Transition name="cal-side">
      <aside
        v-if="layout === 'wide' || sideOpen"
        ref="side"
        class="cal-side"
        :class="{ 'is-pulled': pull }"
        :style="pull ? { transform: `translateY(${pull}px)` } : null"
        :role="layout === 'wide' ? 'complementary' : 'dialog'"
        :aria-label="selected ? `Mudança de ${selected.name}` : 'Dia escolhido'"
        tabindex="-1"
      >
        <div
          v-if="layout === 'compact'"
          class="cal-side__grab"
          aria-hidden="true"
          @pointerdown="startPull"
          @pointermove="movePull"
          @pointerup="endPull"
          @pointercancel="endPull"
        />
        <div v-if="selected || layout !== 'wide'" class="cal-side__bar">
          <button
            v-if="selected && layout !== 'compact'"
            type="button"
            class="cal-side__back"
            @click="back"
          >
            <Icon icon="i-lucide-chevron-left" />
            {{ day === today ? 'Hoje' : longDay(day, today) }}
          </button>
          <button
            v-if="layout !== 'wide'"
            type="button"
            class="cal-side__close"
            aria-label="Fechar"
            @click="closeSide"
          >
            <Icon icon="i-lucide-x" />
          </button>
        </div>
        <MoveDetails v-if="selected" :move="selected" :edit="edit" />
        <DayPanel v-else :day="day" :events="shownEvents" :moves="moves" />
      </aside>
    </Transition>

    <dialog
      ref="dialog"
      class="cal-confirm"
      aria-labelledby="cal-confirm-title"
      @close="drop = null"
    >
      <template v-if="drop">
        <span class="cal-tile" :class="`is-${drop.kind}`">
          <Icon :icon="KINDS[drop.kind].icon" />
        </span>
        <h2 id="cal-confirm-title">
          Mudar a {{ KINDS[drop.kind].name.toLowerCase() }} de
          {{ drop.move.name }}?
        </h2>
        <p>
          De {{ drop.from }} para <b>{{ drop.to }}</b>
        </p>
        <p v-if="drop.delivery">
          A entrega vai junto, para <b>{{ drop.delivery }}</b>
        </p>
        <p v-if="drop.impossible" class="is-wrong" role="alert">
          A entrega não pode ficar antes da coleta.
        </p>
        <div>
          <button type="button" class="fin-btn" @click="closeDrop">
            Cancelar
          </button>
          <button
            type="button"
            class="fin-btn is-main"
            :disabled="drop.impossible || busy[`dates-${drop.move.id}`]"
            @click="confirmDrop"
          >
            {{ busy[`dates-${drop.move.id}`] ? 'Salvando…' : 'Mudar' }}
          </button>
        </div>
      </template>
    </dialog>
  </section>
</template>

<style scoped>
.cal-page {
  position: relative;
  display: flex;
  flex: 1;
  width: 100%;
  min-width: 0;
  height: 100%;
  min-height: 0;
  overflow: hidden;
  background: var(--f-paper);
}

.cal-page__main {
  display: flex;
  flex: 1;
  flex-direction: column;
  gap: 0.75rem;
  min-width: 0;
  min-height: 0;
  padding: 1rem 1.25rem 1.25rem;
}

/* ---- Toolbar */
.cal-top {
  position: relative;
  z-index: 5;
  display: flex;
  flex-wrap: wrap;
  gap: 0.625rem 0.75rem;
  align-items: center;
}

.cal-top h1 {
  margin: 0;
  font-size: 1.625rem;
  font-weight: 700;
  line-height: 1.2;
  letter-spacing: -0.02em;
}

.cal-top h1 span {
  font-weight: 400;
  color: var(--f-ink-2);
}

.cal-top__nav {
  display: flex;
  align-items: center;
  margin-right: auto;
}

.cal-top__nav button {
  display: grid;
  place-items: center;
  min-width: 2rem;
  height: 2rem;
  font-size: 1.125rem;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
  border-radius: 999px;
}

.cal-top__nav .is-today {
  padding: 0 0.75rem;
  font-size: var(--t-sm);
  font-weight: 600;
  color: var(--f-ink);
  background: var(--f-field);
}

.cal-top__views {
  width: 14.5rem;
}

.cal-search {
  position: relative;
  width: 15rem;
}

.cal-search__icon {
  position: absolute;
  top: 50%;
  left: 0.625rem;
  width: 1rem;
  height: 1rem;
  color: var(--f-ink-3);
  pointer-events: none;
  transform: translateY(-50%);
}

.cal-search input.fin-input.fin-input {
  padding-left: 2rem !important;
}

.cal-search input::-webkit-search-cancel-button {
  display: none;
}

.cal-search__list {
  position: absolute;
  top: calc(100% + 0.375rem);
  right: 0;
  width: max(100%, 17rem);
  padding: 0.25rem;
  margin: 0;
  list-style: none;
  background: var(--f-card);
  border-radius: 0.875rem;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 12px 32px rgb(40 25 15 / 0.2);
}

.cal-search__list button {
  display: flex;
  gap: 0.625rem;
  align-items: center;
  width: 100%;
  padding: 0.4375rem 0.5rem;
  color: inherit;
  text-align: left;
  background: transparent;
  border: 0;
  border-radius: 0.625rem;
}

.cal-search__list span:last-child {
  display: flex;
  flex-direction: column;
  min-width: 0;
}

.cal-search__list b {
  overflow: hidden;
  font-size: var(--t-sm);
  font-weight: 600;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.cal-search__list small {
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

.cal-search__none {
  padding: 0.75rem;
  font-size: var(--t-sm);
  color: var(--f-ink-2);
}

/* ---- Legend, count and filter in one */
.cal-filters {
  display: flex;
  flex-shrink: 0;
  flex-wrap: wrap;
  gap: 0.5rem;
}

.cal-filters button {
  --k: var(--f-amber);
  --k-soft: var(--f-amber-soft);
  --k-fill: var(--f-amber-fill);

  display: inline-flex;
  gap: 0.4375rem;
  align-items: center;
  height: 2.125rem;
  padding: 0 0.75rem 0 0.3125rem;
  font-size: var(--t-sm);
  font-weight: 500;
  color: var(--f-ink);
  white-space: nowrap;
  background: var(--f-card);
  border: 0;
  border-radius: 999px;
  box-shadow: 0 0 0 0.5px var(--f-line);
  transition:
    background-color 150ms ease,
    box-shadow 150ms ease;
}

.cal-filters .is-pickup {
  --k: var(--c-pickup);
  --k-soft: var(--c-pickup-soft);
  --k-fill: var(--c-pickup-fill);
}

.cal-filters .is-delivery {
  --k: var(--c-delivery);
  --k-soft: var(--c-delivery-soft);
  --k-fill: var(--c-delivery-fill);
}

.cal-filters .is-done {
  --k: var(--f-ink-2);
  --k-soft: var(--f-field);
}

.cal-filters__icon {
  display: grid;
  place-items: center;
  width: 1.5rem;
  height: 1.5rem;
  font-size: var(--t-md);
  color: #fff;
  background: var(--k-fill);
  border-radius: 999px;
}

.cal-filters .is-done .cal-filters__icon {
  color: var(--f-ink-2);
  background: var(--f-field);
}

.cal-filters b {
  font-weight: 700;
  color: var(--k);
}

.cal-filters .is-zero {
  color: var(--f-ink-2);
}

.cal-filters .is-zero b {
  color: var(--f-ink-2);
}

.cal-filters .is-zero .cal-filters__icon {
  color: var(--f-ink-2);
  background: var(--f-field);
}

.cal-filters .is-on {
  background: var(--k-soft);
  box-shadow: inset 0 0 0 1.5px var(--k);
}

.cal-filters__clear {
  width: 0.875rem;
  height: 0.875rem;
  color: var(--f-ink-2);
}

/* ---- The view */
.cal-page__view {
  position: relative;
  flex: 1;
  min-height: 0;
}

.shows-list .cal-page__view {
  padding-right: 0.25rem;
  margin-right: -0.25rem;
  overflow-y: auto;
}

.cal-loading {
  position: absolute;
  top: -0.4375rem;
  right: 0;
  left: 0;
  height: 0.125rem;
  overflow: hidden;
  border-radius: 999px;
}

.cal-loading::after {
  display: block;
  width: 35%;
  height: 100%;
  content: '';
  background: var(--f-accent);
  border-radius: inherit;
  animation: cal-loading 1.1s ease-in-out infinite;
}

@keyframes cal-loading {
  from {
    transform: translateX(-100%);
  }

  to {
    transform: translateX(290%);
  }
}

.cal-page__state {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  align-items: center;
  max-width: 26rem;
  padding: 3rem 1rem;
  margin: 0 auto;
  font-size: var(--t-md);
  line-height: 1.5;
  color: var(--f-ink-2);
  text-align: center;
}

.cal-page__state p {
  margin: 0;
}

.cal-page__note {
  display: flex;
  flex-shrink: 0;
  gap: 0.5rem;
  align-items: flex-start;
  align-self: flex-start;
  padding: 0.5rem 0.75rem;
  margin: 0;
  font-size: var(--t-sm);
  line-height: 1.4;
  color: var(--f-ink-2);
  background: var(--f-paper);
  border: 0.5px solid var(--f-line);
  border-radius: 0.625rem;
}

.cal-page__note > :first-child {
  flex-shrink: 0;
  margin-top: 0.125rem;
}

/* ---- Details */
.cal-side {
  flex-shrink: 0;
  width: clamp(22.5rem, 18vw, 30rem);
  height: 100%;
  padding: 1.125rem 1.125rem 1.5rem;
  overflow-y: auto;
  overscroll-behavior: contain;
  background: var(--f-paper);
  border-left: 0.5px solid var(--f-line);
  outline: none;
}

/* It takes the focus to be read aloud, not to be marked. */
.cal-side.cal-side[tabindex]:focus-visible {
  outline: none;
}

.cal-side__bar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  min-height: 2rem;
  margin: -0.375rem -0.375rem 0.5rem;
}

.cal-side__back {
  display: inline-flex;
  gap: 0.125rem;
  align-items: center;
  height: 2rem;
  padding: 0 0.625rem 0 0.25rem;
  font-size: var(--t-sm);
  font-weight: 550;
  color: var(--f-accent);
  background: transparent;
  border: 0;
  border-radius: 999px;
}

.cal-side__back > :first-child {
  width: 1.125rem;
  height: 1.125rem;
}

.cal-side__close {
  display: grid;
  place-items: center;
  width: 2rem;
  height: 2rem;
  margin-left: auto;
  font-size: 1rem;
  color: var(--f-ink-2);
  background: var(--f-field);
  border: 0;
  border-radius: 999px;
}

.cal-veil {
  position: absolute;
  inset: 0;
  z-index: 20;
  background: rgb(30 20 12 / 0.28);
}

.is-medium .cal-side {
  position: absolute;
  top: 0.625rem;
  right: 0.625rem;
  bottom: 0.625rem;
  z-index: 21;
  width: min(23.5rem, calc(100% - 4rem));
  height: auto;
  border: 0;
  border-radius: 1.25rem;
  box-shadow: 0 18px 50px rgb(30 18 10 / 0.3);
}

.cal-side-enter-active,
.cal-side-leave-active {
  transition: transform 320ms cubic-bezier(0.32, 0.72, 0, 1);
}

.cal-side-leave-active {
  transition-duration: 220ms;
}

.is-medium .cal-side-enter-from,
.is-medium .cal-side-leave-to {
  transform: translateX(calc(100% + 1rem));
}

.is-compact .cal-side-enter-from,
.is-compact .cal-side-leave-to {
  transform: translateY(100%) !important;
}

.cal-veil-enter-active,
.cal-veil-leave-active {
  transition: opacity 220ms ease;
}

.cal-veil-enter-from,
.cal-veil-leave-to {
  opacity: 0;
}

/* ---- Phones */
.is-compact.cal-page {
  display: block;
  overflow-y: auto;
}

.is-compact .cal-page__main {
  padding: 0.875rem 0.875rem 5.5rem;
}

.is-compact .cal-top h1 {
  font-size: 1.375rem;
}

.is-compact .cal-top__nav {
  margin-right: 0;
  margin-left: auto;
}

.is-compact .cal-top__nav button {
  min-width: 2.25rem;
  height: 2.5rem;
}

.is-compact .cal-top__views,
.is-compact .cal-search {
  width: 100%;
}

.is-compact .cal-search__list {
  width: 100%;
}

.is-compact .cal-filters {
  flex-wrap: nowrap;
  padding: 1px 0.875rem;
  margin: 0 -0.875rem;
  overflow-x: auto;
  scrollbar-width: none;
}

.is-compact .cal-filters button {
  flex-shrink: 0;
  height: 2.5rem;
}

.is-compact .cal-page__view {
  height: auto;
  overflow: visible;
}

.cal-page__inline {
  margin-top: 1.25rem;
}

.is-compact .cal-veil {
  position: fixed;
  z-index: 60;
}

.is-compact .cal-side {
  position: fixed;
  right: 0;
  bottom: 0;
  left: 0;
  z-index: 61;
  width: 100%;
  height: auto;
  max-height: min(90dvh, 100% - 2.5rem);
  padding: 0 1rem calc(1.25rem + env(safe-area-inset-bottom));
  border: 0;
  border-radius: 1.5rem 1.5rem 0 0;
  box-shadow: 0 -10px 40px rgb(30 18 10 / 0.28);
}

.cal-side.is-pulled {
  transition: none;
}

.cal-side__grab {
  position: sticky;
  top: 0;
  z-index: 2;
  height: 1.375rem;
  margin: 0 -1rem;
  touch-action: none;
  cursor: grab;
  background: var(--f-paper);
}

.cal-side__grab::after {
  position: absolute;
  top: 0.5rem;
  left: 50%;
  width: 2.25rem;
  height: 0.3125rem;
  content: '';
  background: rgb(var(--c-ink-rgb) / 0.22);
  border-radius: 999px;
  transform: translateX(-50%);
}

.is-compact .cal-side__bar {
  position: absolute;
  top: 0.875rem;
  right: 1.125rem;
  z-index: 3;
  margin: 0;
}

.is-compact .cal-side__close {
  width: 2.25rem;
  height: 2.25rem;
}

/* ---- Confirmation of a drop */
.cal-confirm {
  width: min(21rem, calc(100vw - 2rem));
  padding: 1.375rem 1.25rem 1.125rem;
  margin: auto;
  font-size: var(--t-sm);
  line-height: 1.5;
  color: var(--f-ink);
  text-align: center;
  background: var(--f-paper);
  border: 0;
  border-radius: 1.375rem;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 24px 60px rgb(30 18 10 / 0.35);
}

.cal-confirm::backdrop {
  background: rgb(30 20 12 / 0.28);
}

.cal-confirm .cal-tile {
  width: 2.75rem;
  height: 2.75rem;
  font-size: 1.5rem;
  border-radius: 0.8125rem;
}

.cal-confirm h2 {
  margin: 0.75rem 0 0.25rem;
  font-size: 0.9375rem;
  font-weight: 650;
  line-height: 1.35;
}

.cal-confirm p {
  margin: 0;
  color: var(--f-ink-2);
}

.cal-confirm p b {
  font-weight: 650;
  color: var(--f-ink);
}

.cal-confirm .is-wrong {
  margin-top: 0.375rem;
  color: var(--f-brick);
}

.cal-confirm > div {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.5rem;
  margin-top: 1.125rem;
}

@media (hover: hover) and (pointer: fine) {
  .cal-top__nav button:hover,
  .cal-side__back:hover,
  .cal-search__list button:hover {
    background: var(--f-field);
  }

  .cal-side__close:hover {
    color: var(--f-ink);
  }

  .cal-filters button:hover:not(.is-on) {
    background: color-mix(in srgb, var(--f-card), var(--f-ink) 5%);
  }
}
</style>
