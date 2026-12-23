<script setup>
import { computed, reactive, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import CalendarAppIcon from 'dashboard/components-next/sidebar/CalendarAppIcon.vue';
import api from 'dashboard/api/rottaCalendar';
import { useAlert } from 'dashboard/composables';
import { useAccount } from 'dashboard/composables/useAccount';
import { useRottaToday } from 'dashboard/composables/useRottaToday';
import { useRottaCalendarAlerts } from 'dashboard/composables/useRottaCalendarAlerts';
import { calendarError } from 'dashboard/composables/useRottaCalendar';
import {
  dateNotices,
  dismissDateNotice,
} from 'dashboard/composables/useRottaDateNotices';
import {
  KINDS,
  crewText,
  dateRange,
  evidence,
  plural,
  relativeDay,
} from 'dashboard/helper/rottaCalendar';
import '../RottaPayments/tokens.css';
import './calendar.css';

// Two notices of the calendar, on any screen of the chat: the people that
// still have to be hired for the next days, and a date the AI has just moved.
const DONE_MS = 7000;

const route = useRoute();
const router = useRouter();
const { accountId } = useAccount();
const today = useRottaToday();
const { rows, hire, later, forget } = useRottaCalendarAlerts(accountId);

const collapsed = ref(window.innerWidth < 640);
const busy = reactive({});
const done = reactive({});
const timers = {};
const keyOf = row => `${row.id}-${row.role}-${row.place}`;
const open = computed(() => rows.value.filter(row => !done[keyOf(row)]));
const title = computed(() => {
  const clients = new Set(open.value.map(({ id }) => id)).size;
  return clients
    ? `${plural(clients, 'mudança próxima', 'mudanças próximas')} sem equipe confirmada`
    : 'Tudo certo com a equipe';
});
// The calendar already shows this list beside the days.
const asks = computed(
  () => rows.value.length > 0 && route.name !== 'rotta_calendar'
);

const run = async (key, task) => {
  if (busy[key]) return false;
  busy[key] = true;
  try {
    await task();
    return true;
  } catch (error) {
    useAlert(calendarError(error));
    return false;
  } finally {
    delete busy[key];
  }
};
const confirm = async row => {
  const key = keyOf(row);
  if (!(await run(key, () => hire(row)))) return;
  done[key] = true;
  timers[key] = window.setTimeout(() => {
    forget(row);
    delete done[key];
  }, DONE_MS);
};
const takeBack = async row => {
  const key = keyOf(row);
  window.clearTimeout(timers[key]);
  if (await run(key, () => hire(row, false))) delete done[key];
};
const notYet = list =>
  run(list.length > 1 ? 'all' : keyOf(list[0]), () => later(list));

const needText = row => {
  const text = crewText(row);
  const what = `${text.charAt(0).toUpperCase()}${text.slice(1)}`;
  return row.city ? `${what} em ${row.city}` : what;
};

const goTo = id =>
  router.push({
    name: 'rotta_calendar',
    params: { accountId: accountId.value },
    query: id ? { cliente: id } : {},
  });

const see = notice => {
  dismissDateNotice(notice.key);
  goTo(notice.id);
};
const undo = async notice => {
  const ids = notice.changes.map(({ id }) => id);
  if (await run(notice.key, () => api.undo(notice.id, ids))) {
    dismissDateNotice(notice.key);
    useAlert('Pronto, a data voltou a ser a de antes.');
  }
};
const sentence = change => {
  const name = KINDS[change.kind].name;
  const day = dateRange(change.to, change.to_end, today.value);
  return change.done ? `${name} feita em ${day}` : `${name} agora em ${day}`;
};
const before = change => {
  if (!change.from) return 'Antes estava sem data';
  const day = dateRange(change.from, change.from_end, today.value);
  return change.done ? `No calendário estava ${day}` : `Antes era ${day}`;
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <TransitionGroup
    tag="div"
    class="rotta-fin rotta-cal cal-notices"
    name="cal-notice"
  >
    <section
      v-for="notice in dateNotices"
      :key="notice.key"
      class="cal-notice"
      role="status"
    >
      <div class="cal-notice__top">
        <Avatar
          :name="notice.name"
          :src="notice.photo"
          :size="40"
          rounded-full
        />
        <div class="cal-notice__text">
          <b>{{ notice.name }}</b>
          <p
            v-for="change in notice.changes"
            :key="change.id"
            :class="`is-${change.kind}`"
          >
            <span>{{ sentence(change) }}</span>
            <small>{{ before(change) }}</small>
          </p>
        </div>
        <button
          type="button"
          class="cal-notice__close"
          aria-label="Fechar aviso"
          @click="dismissDateNotice(notice.key)"
        >
          <Icon icon="i-lucide-x" />
        </button>
      </div>
      <p v-if="notice.changes[0].quote" class="cal-notice__quote">
        <Icon icon="i-lucide-sparkles" />
        <span>
          {{ evidence(notice.changes[0]) }}:
          <q>{{ notice.changes[0].quote }}</q>
        </span>
      </p>
      <div class="cal-notice__buttons">
        <button
          type="button"
          class="fin-btn"
          :disabled="busy[notice.key]"
          @click="undo(notice)"
        >
          {{ busy[notice.key] ? 'Voltando…' : 'Desfazer' }}
        </button>
        <button type="button" class="fin-btn is-main" @click="see(notice)">
          Ver no calendário
        </button>
      </div>
    </section>

    <section
      v-if="asks"
      key="helpers"
      class="cal-notice is-helpers"
      aria-label="Equipe para contratar"
    >
      <header class="cal-notice__top">
        <span class="cal-notice__app"><CalendarAppIcon /></span>
        <div class="cal-notice__text">
          <b>A equipe já foi contratada?</b>
          <p>{{ title }}</p>
        </div>
        <button
          type="button"
          class="cal-notice__close"
          :aria-label="collapsed ? 'Abrir a lista' : 'Recolher a lista'"
          :aria-expanded="!collapsed"
          @click="collapsed = !collapsed"
        >
          <Icon
            :icon="collapsed ? 'i-lucide-chevron-down' : 'i-lucide-chevron-up'"
          />
        </button>
      </header>
      <template v-if="!collapsed">
        <ul class="cal-notice__list">
          <li
            v-for="row in rows"
            :key="keyOf(row)"
            :class="[`is-${row.kind}`, { 'is-done': done[keyOf(row)] }]"
          >
            <button
              type="button"
              class="cal-notice__who"
              :aria-label="`Ver ${row.name} no calendário`"
              @click="goTo(row.id)"
            >
              <span class="cal-notice__photo">
                <Avatar
                  :name="row.name"
                  :src="row.photo || ''"
                  :size="36"
                  rounded-full
                />
                <span class="cal-tile">
                  <Icon :icon="KINDS[row.kind].icon" />
                </span>
              </span>
              <span>
                <b>{{ row.name }}</b>
                <span class="cal-notice__what">
                  {{ KINDS[row.kind].name }} {{ relativeDay(row.day, today) }}
                </span>
                <span>
                  {{ needText(row) }}
                </span>
              </span>
            </button>
            <div v-if="done[keyOf(row)]" class="cal-notice__done">
              <span><Icon icon="i-lucide-circle-check" /> Contratado</span>
              <button
                type="button"
                class="fin-btn is-plain"
                :disabled="busy[keyOf(row)]"
                @click="takeBack(row)"
              >
                Desfazer
              </button>
            </div>
            <div v-else class="cal-notice__buttons">
              <button
                type="button"
                class="fin-btn"
                :disabled="busy[keyOf(row)]"
                title="Pergunto de novo mais tarde"
                @click="notYet([row])"
              >
                Ainda não
              </button>
              <button
                type="button"
                class="fin-btn is-good"
                :disabled="busy[keyOf(row)]"
                @click="confirm(row)"
              >
                {{ busy[keyOf(row)] ? 'Salvando…' : 'Já contratei' }}
              </button>
            </div>
          </li>
        </ul>
        <footer class="cal-notice__foot">
          <button
            v-if="open.length > 1"
            type="button"
            class="fin-btn is-plain"
            :disabled="busy.all"
            @click="notYet(open)"
          >
            Lembrar todos depois
          </button>
          <button type="button" class="fin-btn is-plain" @click="goTo()">
            Abrir o calendário
          </button>
        </footer>
      </template>
    </section>
  </TransitionGroup>
</template>

<style scoped>
.cal-notices {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}

.cal-notice {
  padding: 0.875rem;
  background: color-mix(in srgb, var(--f-paper) 86%, transparent);
  border-radius: 1.25rem;
  box-shadow:
    0 0 0 0.5px rgb(var(--c-ink-rgb) / 0.16),
    inset 0 0.5px 0 rgb(255 255 255 / 0.45),
    0 14px 38px rgb(40 25 15 / 0.22),
    0 2px 6px rgb(40 25 15 / 0.1);
  backdrop-filter: blur(28px) saturate(1.6);
}

.dark .cal-notice {
  box-shadow:
    0 0 0 0.5px rgb(255 245 230 / 0.16),
    0 14px 38px rgb(0 0 0 / 0.5);
}

@media (prefers-reduced-transparency: reduce) {
  .cal-notice {
    background: var(--f-paper);
    backdrop-filter: none;
  }
}

.cal-notice__top {
  display: flex;
  gap: 0.625rem;
  align-items: flex-start;
}

.cal-notice__app {
  flex-shrink: 0;
  font-size: 0;
}

.cal-notice__app :deep(.rotta-cal-appicon.rotta-cal-appicon) {
  width: 2.25rem;
  height: 2.25rem;
  border-radius: 0.5625rem;
}

.cal-notice__text {
  flex: 1;
  min-width: 0;
  font-size: var(--t-sm);
  line-height: 1.4;
}

.cal-notice__text b {
  display: block;
  font-size: var(--t-md);
  font-weight: 650;
  line-height: 1.3;
}

.cal-notice__text p {
  margin: 0.0625rem 0 0;
  color: var(--f-ink-2);
}

.cal-notice__text p span {
  display: block;
  font-weight: 600;
  color: var(--k);
}

.cal-notice__text small {
  font-size: var(--t-xs);
}

.cal-notice__close {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 1.75rem;
  height: 1.75rem;
  margin: -0.25rem -0.25rem 0 0;
  font-size: 1rem;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
  border-radius: 999px;
}

.cal-notice__quote {
  display: flex;
  gap: 0.375rem;
  padding: 0.5rem 0.625rem;
  margin: 0.625rem 0 0;
  font-size: var(--t-sm);
  line-height: 1.4;
  color: var(--f-ink-2);
  background: var(--f-field);
  border-radius: 0.75rem;
}

.cal-notice__quote > :first-child {
  flex-shrink: 0;
  width: 0.9375rem;
  height: 0.9375rem;
  margin-top: 0.125rem;
}

.cal-notice__quote q {
  color: var(--f-ink);
}

.cal-notice__buttons {
  display: grid;
  grid-template-columns: 1fr 1.3fr;
  gap: 0.5rem;
  margin-top: 0.625rem;
}

.cal-notice__list {
  max-height: min(24rem, 48vh);
  padding: 0;
  margin: 0.75rem 0 0;
  overflow-y: auto;
  list-style: none;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.cal-notice__list li {
  padding: 0.6875rem 0.75rem;
  transition: background-color 200ms ease;
}

.cal-notice__list li + li {
  border-top: 0.5px solid var(--f-line);
}

.cal-notice__list li.is-done {
  background: var(--f-sage-soft);
}

.cal-notice__who {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  width: 100%;
  padding: 0;
  font-size: var(--t-sm);
  line-height: 1.35;
  color: var(--f-ink-2);
  text-align: left;
  background: transparent;
  border: 0;
}

.cal-notice__who > span:last-child {
  display: flex;
  flex-direction: column;
  min-width: 0;
}

.cal-notice__who b {
  overflow: hidden;
  font-size: var(--t-md);
  font-weight: 600;
  color: var(--f-ink);
  text-overflow: ellipsis;
  white-space: nowrap;
}

.cal-notice__what {
  font-weight: 600;
  color: var(--k);
}

.cal-notice__photo {
  position: relative;
  flex-shrink: 0;
}

.cal-notice__photo .cal-tile {
  position: absolute;
  right: -0.375rem;
  bottom: -0.25rem;
  width: 1.1875rem;
  height: 1.1875rem;
  font-size: var(--t-2xs);
  border-radius: 0.375rem;
  box-shadow: 0 0 0 2px var(--f-card);
}

.cal-notice__done {
  display: flex;
  align-items: center;
  justify-content: space-between;
  min-height: 2rem;
  margin-top: 0.625rem;
  font-size: var(--t-sm);
  font-weight: 600;
  color: var(--f-sage);
}

.cal-notice__done span {
  display: inline-flex;
  gap: 0.3125rem;
  align-items: center;
}

.cal-notice__foot {
  display: flex;
  justify-content: space-between;
  margin: 0.375rem -0.25rem -0.375rem;
}

.cal-notice__foot .fin-btn:only-child {
  margin-left: auto;
}

.cal-notice-enter-active {
  transition:
    transform 320ms var(--f-ease, ease-out),
    opacity 200ms ease;
}

.cal-notice-leave-active {
  transition: opacity 150ms ease;
}

.cal-notice-enter-from {
  opacity: 0;
  transform: translateX(1.5rem);
}

.cal-notice-leave-to {
  opacity: 0;
}

@media (hover: hover) and (pointer: fine) {
  .cal-notice__close:hover {
    color: var(--f-ink);
    background: var(--f-field);
  }

  .cal-notice__who:hover b {
    text-decoration: underline;
    text-underline-offset: 2px;
  }
}

@media (pointer: coarse) {
  .cal-notice__close {
    width: 2.5rem;
    height: 2.5rem;
    margin: -0.375rem -0.375rem 0 0;
  }
}
</style>
