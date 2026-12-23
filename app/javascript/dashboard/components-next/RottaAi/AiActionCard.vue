<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, onMounted, ref, watch } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { ACTION_ICONS, UNDOABLE, messageTime } from 'dashboard/helper/rottaAi';

// Something the AI prepared and only happens when the agent approves: what
// changes, from what to what, and what it causes.
const props = defineProps({
  action: { type: Object, required: true },
  // Approve or undo on its way to the server.
  busy: { type: Boolean, default: false },
});
const emit = defineEmits(['approve', 'reject', 'undo', 'open']);

const accountLabels = useMapGetter('labels/getLabels');
const state = computed(() => (props.busy ? 'running' : props.action.state));
const isWaiting = computed(() => ['pending', 'failed'].includes(state.value));
const isText = computed(() => ['mensagem', 'nota'].includes(props.action.type));
const icon = computed(() => ACTION_ICONS[props.action.type]);
const canUndo = computed(
  () => state.value === 'done' && UNDOABLE.includes(props.action.type)
);
const approveLabel = computed(
  () =>
    ({ mensagem: 'Aprovar e enviar', nota: 'Criar nota' })[props.action.type] ||
    'Aprovar'
);
const outcome = computed(() => {
  const when = props.action.at ? ` às ${messageTime(props.action.at)}` : '';
  return {
    running: 'Fazendo…',
    done: props.action.type === 'mensagem' ? `Enviada${when}` : `Feito${when}`,
    rejected: 'Você preferiu não fazer',
    undone: `Desfeito${when}`,
  }[state.value];
});

const text = ref('');
const field = ref(null);
const fit = () => {
  if (!field.value) return;
  field.value.style.height = 'auto';
  field.value.style.height = `${Math.min(field.value.scrollHeight + 2, 320)}px`;
};
watch(
  () => props.action.params?.text,
  value => {
    text.value = value || '';
    nextTick(fit);
  },
  { immediate: true }
);
onMounted(fit);

const colorOf = title =>
  accountLabels.value.find(label => label.title === title)?.color || '#8a8176';
const nameOf = title => title.replace(/-/g, ' ');
const labelRows = computed(() => {
  if (props.action.type !== 'etiquetas') return [];
  const { add = [], remove = [] } = props.action.params || {};
  return [
    { key: 'remove', name: 'Sai', labels: remove },
    { key: 'add', name: 'Entra', labels: add },
  ].filter(row => row.labels.length);
});
const change = computed(() => {
  const from = props.action.before?.text;
  const to = props.action.after?.text;
  return to ? { from, to } : null;
});
</script>

<template>
  <article class="ai-act" :class="`is-${state}`" :aria-busy="busy">
    <header class="ai-act__head">
      <span class="ai-act__icon" aria-hidden="true">
        <span :class="icon" class="size-4" />
      </span>
      <span class="ai-act__title">{{ action.title }}</span>
    </header>

    <dl v-if="labelRows.length" class="ai-act__rows">
      <div v-for="row in labelRows" :key="row.key" class="ai-act__row">
        <dt>{{ row.name }}</dt>
        <dd class="ai-act__labels">
          <span
            v-for="title in row.labels"
            :key="title"
            class="ai-act__label"
            :class="{ 'is-out': row.key === 'remove' }"
          >
            <i :style="{ background: colorOf(title) }" aria-hidden="true" />
            {{ nameOf(title) }}
          </span>
        </dd>
      </div>
    </dl>
    <p v-else-if="change" class="ai-act__change">
      <template v-if="change.from">
        <s>{{ change.from }}</s>
        <span class="i-lucide-arrow-right size-3.5" aria-label="para" />
      </template>
      <strong>{{ change.to }}</strong>
    </p>
    <dl v-else-if="action.changes" class="ai-act__fields">
      <div v-for="item in action.changes" :key="item.label">
        <dt>{{ item.label }}</dt>
        <dd>
          <s v-if="item.from">{{ item.from }}</s>
          <span>{{ item.to }}</span>
        </dd>
      </div>
    </dl>
    <template v-else-if="isText">
      <textarea
        v-if="isWaiting"
        ref="field"
        v-model="text"
        rows="2"
        class="fin-input ai-act__text"
        :aria-label="action.title"
        @input="fit"
      />
      <p v-else class="ai-act__sent">{{ action.params.text }}</p>
    </template>

    <p v-if="action.note" class="ai-act__note">{{ action.note }}</p>
    <p v-if="action.warning && isWaiting" class="ai-warn">
      <span class="i-lucide-triangle-alert size-4" aria-hidden="true" />
      <span>{{ action.warning }}</span>
    </p>
    <p v-if="action.error" class="ai-warn is-error" role="alert">
      <span class="i-lucide-circle-x size-4" aria-hidden="true" />
      <span>{{ action.error }}</span>
    </p>

    <footer v-if="state === 'ready'" class="ai-act__foot">
      <button type="button" class="fin-btn is-main" @click="emit('open')">
        Abrir
      </button>
    </footer>
    <footer v-else-if="isWaiting" class="ai-act__foot">
      <button type="button" class="fin-btn is-plain" @click="emit('reject')">
        Agora não
      </button>
      <button
        type="button"
        class="fin-btn is-good"
        :disabled="isText && !text.trim()"
        @click="emit('approve', isText ? text : '')"
      >
        <span class="i-lucide-check size-3.5" aria-hidden="true" />
        {{ state === 'failed' ? 'Tentar de novo' : approveLabel }}
      </button>
    </footer>
    <footer v-else class="ai-act__foot is-outcome" role="status">
      <span class="ai-act__outcome">
        <span
          :class="{
            'i-lucide-loader-circle animate-spin': state === 'running',
            'i-lucide-check': state === 'done',
            'i-lucide-minus': state === 'rejected',
            'i-lucide-undo-2': state === 'undone',
          }"
          class="size-3.5"
          aria-hidden="true"
        />
        {{ outcome }}
      </span>
      <button
        v-if="canUndo"
        type="button"
        class="fin-btn is-plain"
        @click="emit('undo')"
      >
        Desfazer
      </button>
    </footer>
  </article>
</template>

<style scoped>
.ai-act {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  padding: 0.75rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.ai-act.is-pending,
.ai-act.is-failed {
  box-shadow:
    0 0 0 1px rgb(var(--rotta-accent-rgb, 176 98 58) / 0.38),
    0 6px 18px rgb(60 40 20 / 0.08);
}

.ai-act.is-rejected,
.ai-act.is-undone {
  opacity: 0.72;
}

.ai-act p {
  margin: 0;
}

.ai-act__head {
  display: flex;
  gap: 0.5rem;
  align-items: center;
}

.ai-act__icon {
  display: grid;
  flex: 0 0 auto;
  width: 1.75rem;
  height: 1.75rem;
  place-items: center;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border-radius: 0.5rem;
}

.is-done .ai-act__icon {
  color: var(--f-sage);
  background: var(--f-sage-soft);
}

.ai-act__title {
  font-size: 0.8125rem;
  font-weight: 650;
  letter-spacing: -0.01em;
}

.ai-act__rows,
.ai-act__fields {
  display: grid;
  gap: 0.5rem;
  margin: 0;
}

.ai-act__row {
  display: grid;
  grid-template-columns: 2.75rem 1fr;
  gap: 0.5rem;
  align-items: baseline;
}

.ai-act dt {
  font-size: 0.75rem;
  color: var(--f-ink-3);
}

.ai-act dd {
  margin: 0;
  font-size: 0.8125rem;
  overflow-wrap: anywhere;
}

.ai-act__labels {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
}

.ai-act__label {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  padding: 0.1875rem 0.625rem;
  font-size: 0.75rem;
  font-weight: 600;
  background: var(--f-field);
  border-radius: 999px;
}

.ai-act__label i {
  width: 0.5rem;
  height: 0.5rem;
  border-radius: 999px;
}

.ai-act__label.is-out {
  color: var(--f-ink-3);
  text-decoration: line-through;
}

.ai-act__change {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  align-items: center;
  font-size: 0.8125rem;
}

.ai-act s {
  color: var(--f-ink-3);
}

.ai-act__fields > div {
  display: grid;
  gap: 0.125rem;
}

.ai-act__fields dd {
  display: flex;
  flex-wrap: wrap;
  gap: 0.125rem 0.5rem;
  white-space: pre-wrap;
}

.ai-act__sent {
  font-size: 0.8125rem;
  line-height: 1.45;
  overflow-wrap: anywhere;
  white-space: pre-wrap;
}

.ai-act__note {
  font-size: 0.75rem;
  line-height: 1.4;
  color: var(--f-ink-2);
}

.ai-act__foot {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  align-items: center;
  justify-content: flex-end;
}

.ai-act__foot.is-outcome {
  justify-content: space-between;
  min-height: 1.75rem;
}

.ai-act__outcome {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-ink-2);
}

.is-done .ai-act__outcome {
  color: var(--f-sage);
}
</style>
