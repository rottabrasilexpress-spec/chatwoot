<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, useId } from 'vue';
import { PROBLEM, countItems, toField } from './docFields';

// One line of the check: the label, the value ready to be changed and how
// sure the chat is of it. A change shows what was there and can be undone.
const props = defineProps({
  field: { type: Object, required: true },
  value: { type: [String, Number, Boolean], default: '' },
  problem: { type: String, default: '' },
  required: { type: Boolean, default: false },
  // The row of the AI reading: { status, note, reason }.
  check: { type: Object, default: null },
  hint: { type: String, default: '' },
  // Different from what the hub has; mine: the agent typed it here.
  changed: { type: Boolean, default: false },
  mine: { type: Boolean, default: false },
  before: { type: String, default: '' },
  reading: { type: Boolean, default: false },
});
const emit = defineEmits(['change', 'undo']);

const id = useId();
const isLong = computed(() =>
  ['address', 'window', 'lines', 'items'].includes(props.field.kind)
);
const inputType = computed(
  () => ({ date: 'date', time: 'time' })[props.field.kind] || 'text'
);
const inputMode = computed(
  () =>
    ({ money: 'numeric', phone: 'tel', cpf: 'numeric' })[props.field.kind] ||
    'text'
);
const rows = computed(() => {
  if (['address', 'window'].includes(props.field.kind)) return 2;
  const lines = String(props.value || '').split('\n').length;
  if (props.field.kind === 'items') return Math.min(Math.max(lines, 5), 14);
  return Math.min(Math.max(lines, 2), 6);
});

// Red holds the PDF back, amber asks for a look, green is confirmed.
const tone = computed(() => {
  if (props.reading) return 'reading';
  if (props.problem) return props.required ? 'stop' : 'look';
  if (props.mine && props.changed) return 'yours';
  if (!props.check) return props.field.optional ? 'none' : 'ok';
  return props.check.status === 'ok' ? 'ok' : 'look';
});
const ICON = {
  ok: 'i-lucide-circle-check',
  yours: 'i-lucide-circle-check',
  look: 'i-lucide-circle-alert',
  stop: 'i-lucide-circle-x',
  reading: 'i-lucide-loader-circle motion-safe:animate-spin',
};
const TONE_TEXT = {
  ok: 'Confirmado',
  yours: 'Alterado por você',
  look: 'Confira',
  stop: 'Precisa preencher',
  reading: 'Lendo',
};
const note = computed(() => {
  if (props.reading) return '';
  const was = props.changed && props.before ? props.before : '';
  if (props.problem)
    return was
      ? `${PROBLEM[props.problem]}. Antes: ${was}`
      : PROBLEM[props.problem];
  if (props.mine && props.changed)
    return was ? `Antes: ${was}` : 'Você preencheu agora';
  return [props.hint, was && `No hub está: ${was}`].filter(Boolean).join(' ');
});
const items = computed(() =>
  props.field.kind === 'items' ? countItems(props.value) : 0
);

const onInput = event => {
  const { value } = event.target;
  const masked = ['money', 'phone', 'cpf'].includes(props.field.kind);
  const next = masked ? toField(props.field, value) : value;
  if (masked) event.target.value = next;
  emit('change', next);
};
const step = amount =>
  emit(
    'change',
    Math.min(Math.max((Number(props.value) || 0) + amount, 0), 20)
  );
</script>

<template>
  <div
    class="doc-field"
    :class="[
      `is-${tone}`,
      field.tone && `at-${field.tone}`,
      { 'is-long': isLong },
    ]"
    :data-field="field.key"
  >
    <label :for="id" class="doc-field__label">
      <span class="doc-field__pin" aria-hidden="true" />
      {{ field.label }}
      <small v-if="items">{{
        items === 1 ? '1 item' : `${items} itens`
      }}</small>
    </label>

    <div class="doc-field__value">
      <textarea
        v-if="isLong"
        :id="id"
        class="fin-input"
        :rows="rows"
        :value="value"
        :placeholder="field.placeholder || ''"
        :aria-invalid="Boolean(problem)"
        :aria-describedby="note ? `${id}-note` : undefined"
        @input="onInput"
      />
      <span v-else-if="field.kind === 'count'" class="doc-field__stepper">
        <button
          type="button"
          :aria-label="`Tirar um: ${field.label}`"
          :disabled="!Number(value)"
          @click="step(-1)"
        >
          <span class="i-lucide-minus size-3.5" aria-hidden="true" />
        </button>
        <output :id="id">{{ value || 0 }}</output>
        <button
          type="button"
          :aria-label="`Pôr mais um: ${field.label}`"
          @click="step(1)"
        >
          <span class="i-lucide-plus size-3.5" aria-hidden="true" />
        </button>
      </span>
      <span
        v-else-if="field.kind === 'choice'"
        class="fin-segments"
        role="group"
        :aria-label="field.label"
      >
        <button
          v-for="option in field.options"
          :key="option.value"
          type="button"
          :class="{ 'is-on': option.value === value }"
          :aria-pressed="option.value === value"
          @click="emit('change', option.value)"
        >
          {{ option.label }}
        </button>
      </span>
      <button
        v-else-if="field.kind === 'toggle'"
        :id="id"
        type="button"
        role="switch"
        class="doc-field__switch"
        :aria-checked="Boolean(value)"
        @click="emit('change', !value)"
      >
        <span aria-hidden="true" />
      </button>
      <input
        v-else
        :id="id"
        class="fin-input"
        :type="inputType"
        :inputmode="inputMode"
        autocomplete="off"
        :value="value"
        :placeholder="reading ? 'Lendo o documento…' : field.placeholder || ''"
        :aria-invalid="Boolean(problem)"
        :aria-describedby="note ? `${id}-note` : undefined"
        @input="onInput"
      />
    </div>

    <span
      v-if="ICON[tone]"
      class="doc-field__mark"
      role="img"
      :aria-label="TONE_TEXT[tone]"
      :title="TONE_TEXT[tone]"
    >
      <span class="size-4" :class="ICON[tone]" aria-hidden="true" />
    </span>
    <p v-if="note || changed" :id="`${id}-note`" class="doc-field__note">
      <span>{{ note }}</span>
      <button
        v-if="changed && before"
        type="button"
        class="doc-field__undo"
        @click="emit('undo')"
      >
        Desfazer
      </button>
    </p>
  </div>
</template>

<style scoped>
.doc-field {
  --mark: var(--f-ink-3);

  display: grid;
  grid-template-columns: 9.5rem minmax(0, 1fr) 1.25rem;
  gap: 0.125rem 0.75rem;
  align-items: center;
  padding: 0.5rem 0.875rem;
}

.doc-field + .doc-field {
  box-shadow: inset 0 1px 0 var(--f-line);
}

.doc-field.is-ok,
.doc-field.is-yours {
  --mark: var(--f-sage);
}

.doc-field.is-look {
  --mark: var(--f-amber);
}

.doc-field.is-stop {
  --mark: var(--f-brick);

  background: var(--f-brick-soft);
}

.doc-field.is-long {
  align-items: start;
}

.doc-field__label {
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 500;
  line-height: 1.3;
  color: var(--f-ink-2);
}

.is-long .doc-field__label {
  padding-top: 0.55rem;
}

.doc-field__label small {
  display: block;
  font-size: 0.75rem;
  font-weight: 400;
  color: var(--f-ink-3);
}

.doc-field__pin {
  display: none;
}

/* Green pickup, red delivery, as everywhere in the chat. */
.at-pickup .doc-field__pin,
.at-delivery .doc-field__pin {
  display: inline-block;
  width: 0.5rem;
  height: 0.5rem;
  margin-right: 0.25rem;
  background: var(--f-sage);
  border-radius: 999px;
}

.at-delivery .doc-field__pin {
  background: var(--f-brick);
}

.doc-field__value {
  min-width: 0;
}

.doc-field__mark {
  display: grid;
  place-items: center;
  color: var(--mark);
}

.is-long .doc-field__mark {
  padding-top: 0.55rem;
}

.doc-field__note {
  display: flex;
  grid-column: 2 / 4;
  gap: 0.5rem;
  margin: 0;
  overflow-wrap: anywhere;
  font-size: 0.75rem;
  line-height: 1.4;
  color: var(--f-ink-2);
}

.is-look .doc-field__note,
.is-stop .doc-field__note {
  color: var(--mark);
}

.doc-field__undo {
  flex: 0 0 auto;
  padding: 0;
  font-size: 0.75rem;
  font-weight: 600;
  line-height: 1.4;
  color: var(--f-accent);
  background: none;
  border: 0;
}

.doc-field__stepper {
  display: inline-flex;
  align-items: center;
  background: var(--f-field);
  border-radius: 0.625rem;
}

.doc-field__stepper button {
  display: grid;
  width: 2.25rem;
  height: 2rem;
  padding: 0;
  place-items: center;
  color: var(--f-ink);
  background: transparent;
  border: 0;
  border-radius: 0.625rem;
}

.doc-field__stepper button:disabled {
  opacity: 0.35;
}

.doc-field__stepper output {
  min-width: 1.75rem;
  font-size: 0.875rem;
  font-weight: 600;
  text-align: center;
}

.doc-field__value .fin-segments {
  max-width: 18rem;
}

.doc-field__switch {
  position: relative;
  width: 2.75rem;
  height: 1.625rem;
  padding: 0;
  background: rgb(var(--rotta-ink-rgb, 60 45 30) / 0.2);
  border: 0;
  border-radius: 999px;
  transition: background-color 180ms ease;
}

.doc-field__switch span {
  position: absolute;
  top: 0.125rem;
  left: 0.125rem;
  width: 1.375rem;
  height: 1.375rem;
  background: #fff;
  border-radius: 999px;
  box-shadow: 0 1px 3px rgb(0 0 0 / 0.25);
  transition: transform 200ms var(--f-ease);
}

.doc-field__switch[aria-checked='true'] {
  background: #35865f;
}

.doc-field__switch[aria-checked='true'] span {
  transform: translateX(1.125rem);
}

@container (max-width: 34rem) {
  .doc-field {
    grid-template-columns: minmax(0, 1fr) 1.25rem;
    gap: 0.25rem 0.5rem;
  }

  .is-long .doc-field__label,
  .is-long .doc-field__mark {
    padding-top: 0;
  }

  .doc-field__label {
    grid-column: 1;
  }

  .doc-field__mark {
    grid-row: 1;
    grid-column: 2;
  }

  .doc-field__value,
  .doc-field__note {
    grid-column: 1 / 3;
  }

  .doc-field__stepper button {
    width: 2.75rem;
    height: 2.5rem;
  }
}
</style>
