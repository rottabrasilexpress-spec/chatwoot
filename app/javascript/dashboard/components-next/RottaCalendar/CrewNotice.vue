<script setup>
import { computed } from 'vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import CalendarAppIcon from 'dashboard/components-next/sidebar/CalendarAppIcon.vue';
import NoticeCard from './NoticeCard.vue';
import { crewKey } from 'dashboard/composables/useRottaCalendarAlerts';
import {
  KINDS,
  crewText,
  plural,
  relativeDay,
} from 'dashboard/helper/rottaCalendar';

// One question for each client: everything that still has to be hired for the
// pickup and for the delivery. The big button answers it all, the small ones a
// single part, and "Ainda não" is for the whole client until the next morning.
const props = defineProps({
  rows: { type: Array, required: true },
  done: { type: Object, required: true },
  busy: { type: Object, required: true },
  today: { type: String, required: true },
  open: { type: Boolean, default: false },
});
const emit = defineEmits(['toggle', 'hire', 'undo', 'later', 'see']);

const clients = computed(() => {
  const byId = new Map();
  props.rows.forEach(row => {
    if (!byId.has(row.id)) byId.set(row.id, { ...row, parts: [] });
    byId.get(row.id).parts.push(row);
  });
  return [...byId.values()].map(client => ({
    ...client,
    left: client.parts.filter(row => !props.done[crewKey(row)]),
    busy:
      props.busy[`crew-${client.id}`] ||
      client.parts.some(row => props.busy[crewKey(row)]),
  }));
});
const waiting = computed(() => clients.value.filter(({ left }) => left.length));
const subtitle = computed(() =>
  waiting.value.length
    ? `${plural(waiting.value.length, 'cliente', 'clientes')} com equipe para contratar`
    : 'Tudo certo com a equipe'
);
const partText = row => {
  const text = crewText(row);
  const what = `${text.charAt(0).toUpperCase()}${text.slice(1)}`;
  return row.city ? `${what} em ${row.city}` : what;
};
const whenText = ({ kind, day }) =>
  `${KINDS[kind].name} ${relativeDay(day, props.today)}`;
const allLeft = computed(() => waiting.value.flatMap(({ left }) => left));
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <NoticeCard
    title="A equipe já foi contratada?"
    :subtitle="subtitle"
    label="Equipe para contratar"
    :open="open"
    @toggle="emit('toggle')"
  >
    <template #icon><CalendarAppIcon /></template>
    <ul class="cal-notice__list">
      <li
        v-for="client in clients"
        :key="client.id"
        :class="{ 'is-done': !client.left.length }"
      >
        <button
          type="button"
          class="cal-notice__who"
          :aria-label="`Ver ${client.name} no calendário`"
          @click="emit('see', client.id)"
        >
          <Avatar
            :name="client.name"
            :src="client.photo || ''"
            :size="36"
            rounded-full
            class="shrink-0"
          />
          <span>
            <b>{{ client.name }}</b>
          </span>
        </button>
        <ul class="cal-crew">
          <li
            v-for="part in client.parts"
            :key="crewKey(part)"
            :class="`is-${part.kind}`"
          >
            <span class="cal-tile"><Icon :icon="KINDS[part.kind].icon" /></span>
            <span class="cal-crew__text">
              <b>{{ whenText(part) }}</b>
              <span>{{ partText(part) }}</span>
            </span>
            <span v-if="done[crewKey(part)]" class="cal-crew__done">
              <Icon icon="i-lucide-circle-check" aria-label="Contratado" />
              <button
                type="button"
                class="fin-btn is-plain"
                :disabled="client.busy"
                @click="emit('undo', part)"
              >
                Desfazer
              </button>
            </span>
            <button
              v-else-if="client.parts.length > 1"
              type="button"
              class="fin-btn cal-crew__one"
              data-act="one"
              :disabled="client.busy"
              :aria-label="`Contratei só: ${partText(part)}, ${KINDS[part.kind].name}`"
              @click="emit('hire', [part])"
            >
              Contratei
            </button>
          </li>
        </ul>
        <div v-if="client.left.length" class="cal-notice__buttons">
          <button
            type="button"
            class="fin-btn"
            data-act="later"
            :disabled="client.busy"
            title="Pergunto de novo amanhã de manhã"
            @click="emit('later', client.left)"
          >
            Ainda não
          </button>
          <button
            type="button"
            class="fin-btn is-good"
            data-act="all"
            :disabled="client.busy"
            @click="emit('hire', client.left)"
          >
            {{
              client.busy
                ? 'Salvando…'
                : client.left.length > 1
                  ? 'Já contratei tudo'
                  : 'Já contratei'
            }}
          </button>
        </div>
        <p v-else class="cal-crew__all">
          <Icon icon="i-lucide-circle-check" /> Equipe contratada
        </p>
      </li>
    </ul>
    <footer class="cal-notice__foot">
      <button
        v-if="waiting.length > 1"
        type="button"
        class="fin-btn is-plain"
        :disabled="busy.all"
        @click="emit('later', allLeft)"
      >
        Lembrar todos amanhã
      </button>
      <button type="button" class="fin-btn is-plain" @click="emit('see')">
        Abrir o calendário
      </button>
    </footer>
  </NoticeCard>
</template>

<style scoped>
.cal-crew {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  padding: 0;
  margin: 0.625rem 0 0;
  list-style: none;
}

.cal-notice__list .cal-crew.cal-crew li {
  display: flex;
  gap: 0.625rem;
  align-items: center;
  padding: 0;
  border: 0;
}

.cal-crew .cal-tile {
  flex-shrink: 0;
  width: 1.625rem;
  height: 1.625rem;
  font-size: 0.875rem;
  border-radius: 0.4375rem;
}

.cal-crew__text {
  flex: 1;
  min-width: 0;
  font-size: var(--t-sm);
  line-height: 1.35;
  color: var(--f-ink-2);
}

.cal-crew__text b {
  display: block;
  font-weight: 600;
  color: var(--k);
}

.cal-crew__text span {
  display: block;
}

.cal-crew__one,
.cal-crew__done {
  flex-shrink: 0;
}

.cal-crew__done,
.cal-crew__all {
  display: inline-flex;
  gap: 0.3125rem;
  align-items: center;
  font-size: var(--t-sm);
  font-weight: 600;
  color: var(--f-sage);
}

.cal-crew__all {
  min-height: 2rem;
  margin: 0.5rem 0 0;
}
</style>
