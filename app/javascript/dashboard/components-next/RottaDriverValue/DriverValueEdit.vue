<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, ref, watch } from 'vue';
import { useStore } from 'dashboard/composables/store';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { parseMoney } from 'dashboard/helper/driverGroup';
import { formatMoney as typedMoney } from '../RottaDocs/docFields';
import {
  canChangeDriverValue,
  driverGroupName,
  driverValueOf,
  saveDriverValue,
} from 'dashboard/helper/rottaDriverValue';

// What the driver gets, changed where it is read. The value is only a text
// until the pencil is touched, and nothing is saved without "Salvar".
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  freightId: { type: String, default: '' },
});
const emit = defineEmits(['saved']);

const store = useStore();
const value = computed(() => driverValueOf(props.contact, props.freightId));
const shown = computed(() => value.value.replace(/^R\$\s*/, 'R$ '));
const canEdit = computed(() =>
  canChangeDriverValue(props.contact, props.freightId)
);

const editing = ref(false);
const draft = ref('');
const saving = ref(false);
const error = ref('');
// The name the WhatsApp group should have after a change.
const newName = ref('');
const copied = ref(false);
const input = ref(null);
const pencil = ref(null);

const isReady = computed(() => Boolean(parseMoney(draft.value)));
const open = async () => {
  draft.value = shown.value;
  error.value = '';
  newName.value = '';
  editing.value = true;
  await nextTick();
  input.value?.focus();
  input.value?.select();
};
const close = async () => {
  editing.value = false;
  await nextTick();
  pencil.value?.focus();
};
const type = event => {
  draft.value = typedMoney(event.target.value);
  event.target.value = draft.value;
};
const save = async () => {
  if (!isReady.value || saving.value) return;
  const before = value.value;
  saving.value = true;
  error.value = '';
  try {
    const changed = await saveDriverValue(
      store,
      props.contact,
      props.freightId,
      draft.value
    );
    if (changed && before)
      newName.value = driverGroupName(
        props.contact,
        props.freightId,
        draft.value
      );
    await close();
    if (changed) emit('saved');
  } catch (failed) {
    error.value = 'O valor não foi salvo. Tente de novo.';
  } finally {
    saving.value = false;
  }
};
const copyName = async () => {
  try {
    await copyTextToClipboard(newName.value);
    copied.value = true;
  } catch (failed) {
    error.value = 'Não foi possível copiar.';
  }
};
watch(
  () => [props.contact?.id, props.freightId],
  () => {
    editing.value = false;
    newName.value = '';
  }
);
watch(newName, () => {
  copied.value = false;
});
</script>

<template>
  <div class="dv">
    <form v-if="editing" class="dv__form" @submit.prevent="save">
      <input
        ref="input"
        class="fin-input dv__input"
        type="text"
        inputmode="numeric"
        autocomplete="off"
        placeholder="R$ 0,00"
        aria-label="Valor do motorista"
        :value="draft"
        :disabled="saving"
        @input="type"
        @keydown.esc.stop.prevent="close"
      />
      <button
        type="submit"
        class="fin-btn is-main"
        :disabled="!isReady || saving"
        :aria-busy="saving"
      >
        {{ saving ? 'Salvando' : 'Salvar' }}
      </button>
      <button
        type="button"
        class="fin-btn is-soft"
        :disabled="saving"
        @click="close"
      >
        Cancelar
      </button>
    </form>
    <button
      v-else-if="canEdit"
      ref="pencil"
      type="button"
      class="dv__value"
      :class="{ 'is-empty': !shown }"
      :aria-label="
        shown
          ? `Trocar o valor do motorista, agora ${shown}`
          : 'Colocar o valor do motorista'
      "
      @click="open"
    >
      {{ shown || 'Colocar valor' }}
      <span class="i-lucide-pencil size-3.5" aria-hidden="true" />
    </button>
    <span v-else>{{ shown || 'Sem valor' }}</span>
    <p v-if="error" class="dv__note is-error" role="alert">{{ error }}</p>
    <p v-else-if="newName" class="dv__note" role="status">
      <span>
        Valor trocado em todo lugar. Se o grupo do WhatsApp já existe, mude o
        nome dele para <strong>{{ newName }}</strong>
      </span>
      <button type="button" class="fin-btn is-soft" @click="copyName">
        <span
          class="size-3.5"
          :class="copied ? 'i-lucide-check' : 'i-lucide-copy'"
          aria-hidden="true"
        />
        {{ copied ? 'Copiado' : 'Copiar nome' }}
      </button>
    </p>
  </div>
</template>

<style scoped>
.dv {
  min-width: 0;
}

.dv__value {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  min-height: 1.75rem;
  padding: 0 0.5rem;
  margin-inline-start: -0.5rem;
  font: inherit;
  color: inherit;
  background: transparent;
  border: 0;
  border-radius: 0.5rem;
}

.dv__value:hover {
  background: var(--f-field);
}

.dv__value > span {
  color: var(--f-accent);
}

.dv__value.is-empty {
  color: var(--f-amber);
}

.dv__form {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  align-items: center;
}

.dv__form .dv__input {
  flex: 0 1 9rem;
  width: 9rem;
}

.dv__note {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  align-items: center;
  max-width: 34rem;
  margin: 0.375rem 0 0;
  font-size: 0.75rem;
  font-weight: 400;
  line-height: 1.4;
  color: var(--f-ink-2);
}

.dv__note > span {
  flex: 1 1 14rem;
}

.dv__note.is-error {
  color: var(--f-amber);
}

@media (pointer: coarse) {
  .dv__value {
    min-height: 2.75rem;
  }
}
</style>
