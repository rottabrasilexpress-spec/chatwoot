<script setup>
import { computed, reactive, ref } from 'vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import FinishChecks from './FinishChecks.vue';
import LabelSwap from './LabelSwap.vue';
import NoticeCard from './NoticeCard.vue';
import { shortPlace } from 'dashboard/helper/rottaRoute';

// "Esta mudança já acabou?": one client at a time, with everything that shows
// it. The click changes the label; nothing changes without it.
const props = defineProps({
  rows: { type: Array, required: true },
  done: { type: Object, required: true },
  busy: { type: Object, required: true },
  today: { type: String, required: true },
  open: { type: Boolean, default: false },
});
const emit = defineEmits(['toggle', 'finish', 'undo', 'later', 'chat']);

// The client being read stays in place when another one arrives or leaves.
const chosen = ref(null);
const position = computed(() => {
  const index = props.rows.findIndex(({ id }) => id === chosen.value);
  return Math.max(index, 0);
});
const row = computed(() => props.rows[position.value]);
const go = step => {
  const count = props.rows.length;
  chosen.value = props.rows[(position.value + step + count) % count].id;
};
const isDone = computed(() => Boolean(props.done[row.value.id]));
const isBusy = computed(() => Boolean(props.busy[`finish-${row.value.id}`]));

const subtitle = computed(() =>
  props.rows.length === 1
    ? props.rows[0].name
    : `${props.rows.length} clientes prontos para finalizar`
);
const places = computed(() =>
  [row.value.origin, row.value.destination].map(shortPlace).filter(Boolean)
);
const start = reactive({ id: null });
const finish = () => {
  // Two quick clicks are one answer.
  if (start.id === row.value.id && isBusy.value) return;
  start.id = row.value.id;
  chosen.value = row.value.id;
  emit('finish', row.value);
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <NoticeCard
    title="Esta mudança já acabou?"
    :subtitle="subtitle"
    label="Mudanças para finalizar"
    :open="open"
    @toggle="emit('toggle')"
  >
    <template #icon>
      <span class="cal-notice__tile is-finish">
        <Icon icon="i-lucide-badge-check" />
      </span>
    </template>

    <div class="cal-finish">
      <header>
        <Avatar
          :name="row.name"
          :src="row.photo || ''"
          :size="40"
          rounded-full
        />
        <div>
          <b>{{ row.name }}</b>
          <p v-if="places.length">
            {{ places[0] }}
            <template v-if="places[1]">
              <Icon icon="i-lucide-arrow-right" />
              <span class="sr-only">para</span>
              {{ places[1] }}
            </template>
          </p>
        </div>
      </header>

      <FinishChecks v-if="!isDone" :row="row" :today="today" />
      <LabelSwap :done="isDone" />
      <p v-if="isDone && row.finish.attention" class="cal-finish__kept">
        Caio Atenção continua na conversa.
      </p>
    </div>

    <div v-if="isDone" class="cal-notice__done" role="status">
      <span><Icon icon="i-lucide-circle-check" /> Mudança finalizada</span>
      <button
        type="button"
        class="fin-btn is-plain"
        :disabled="isBusy"
        @click="emit('undo', row)"
      >
        {{ isBusy ? 'Voltando…' : 'Desfazer' }}
      </button>
    </div>
    <template v-else>
      <div class="cal-notice__buttons">
        <button
          type="button"
          class="fin-btn"
          :disabled="isBusy"
          title="Pergunto de novo amanhã"
          @click="emit('later', row)"
        >
          Ainda não
        </button>
        <button
          type="button"
          class="fin-btn is-good"
          :disabled="isBusy"
          @click="finish"
        >
          <template v-if="isBusy">Finalizando…</template>
          <template v-else>
            {{ row.finish.delivered ? 'Finalizar' : 'Já foi entregue' }}
          </template>
        </button>
      </div>
      <footer class="cal-notice__foot">
        <span v-if="rows.length > 1" class="cal-finish__pager">
          <button type="button" aria-label="Cliente anterior" @click="go(-1)">
            <Icon icon="i-lucide-chevron-left" />
          </button>
          <span>{{ position + 1 }} de {{ rows.length }}</span>
          <button type="button" aria-label="Próximo cliente" @click="go(1)">
            <Icon icon="i-lucide-chevron-right" />
          </button>
        </span>
        <button
          type="button"
          class="fin-btn is-plain"
          @click="emit('chat', row)"
        >
          Ver a conversa
        </button>
      </footer>
    </template>
  </NoticeCard>
</template>

<style scoped>
.cal-finish {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  padding: 0.75rem;
  margin-top: 0.75rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.cal-finish header {
  display: flex;
  gap: 0.625rem;
  align-items: center;
}

.cal-finish header > div {
  flex: 1;
  min-width: 0;
}

.cal-finish header b {
  display: block;
  overflow: hidden;
  font-size: var(--t-md);
  font-weight: 650;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.cal-finish header p {
  display: flex;
  flex-wrap: wrap;
  gap: 0 0.25rem;
  align-items: center;
  margin: 0;
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

.cal-finish__pager {
  display: inline-flex;
  flex-shrink: 0;
  gap: 0.125rem;
  align-items: center;
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

.cal-finish__pager button {
  display: grid;
  place-items: center;
  width: 1.625rem;
  height: 1.625rem;
  font-size: 0.875rem;
  color: var(--f-ink);
  background: var(--f-field);
  border: 0;
  border-radius: 999px;
}

.cal-finish__kept {
  margin: -0.375rem 0 0;
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

@media (pointer: coarse) {
  .cal-finish__pager button {
    width: 2.25rem;
    height: 2.25rem;
  }
}
</style>
