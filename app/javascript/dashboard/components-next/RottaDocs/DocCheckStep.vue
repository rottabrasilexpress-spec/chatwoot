<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import DocField from './DocField.vue';
import DocPapers from './DocPapers.vue';
import { brDay, countItems, groupsFor, problemOf } from './docFields';

// Step 1: every value the document will carry, ready to be corrected, and
// the papers that go with it.
const props = defineProps({
  type: { type: String, required: true },
  maker: { type: Object, required: true },
});
const emit = defineEmits(['driver']);

const { t } = useI18n();
const {
  changed,
  checkFailed,
  checking,
  checks,
  form,
  isNew,
  known,
  reading,
  seconds,
  several,
  stored,
  touched,
} = props.maker;

const groups = computed(() =>
  groupsFor(props.type).map(group => ({
    ...group,
    fields: group.fields.filter(
      field => !field.onlyWith || form[field.onlyWith]
    ),
  }))
);
// On a new client nothing was there before: only what the hub already had
// can be "changed".
const isChanged = key =>
  (!isNew.value || Boolean(known.value)) && changed.value.includes(key);
const before = field => {
  const value = stored.value[field.key];
  if (field.kind === 'date') return brDay(value);
  if (field.kind === 'items')
    return countItems(value) ? `${countItems(value)} itens` : '';
  if (field.kind === 'lines') return String(value || '').replace(/\n/g, ', ');
  if (field.kind === 'toggle') return value ? 'Sim' : 'Não';
  if (field.kind === 'choice')
    return field.options.find(item => item.value === value)?.label || '';
  return String(value ?? '');
};
const checkNote = row => {
  if (!row) return '';
  if (row.reason) return row.reason;
  if (row.note === 'several')
    return t('ROTTA_HUB.CONTRACT.NOTES.several', {
      others: (row.others || []).join(' · '),
    });
  if (row.note === 'count') return 'Confira a lista com o cliente.';
  return row.note ? t(`ROTTA_HUB.CONTRACT.NOTES.${row.note}`) : '';
};
const isRead = key =>
  reading.value === 'reading' &&
  ['name', 'document', 'birthDate'].includes(key);
</script>

<template>
  <div class="doc-check">
    <div
      v-if="checking || checkFailed || Object.keys(checks).length"
      class="doc-check__reading"
      aria-live="polite"
    >
      <p
        :class="checking ? 'is-reading' : checkFailed ? 'is-failed' : 'is-done'"
      >
        <span
          class="size-4"
          :class="
            checking
              ? 'i-lucide-loader-circle motion-safe:animate-spin'
              : checkFailed
                ? 'i-lucide-circle-alert'
                : 'i-lucide-circle-check'
          "
          aria-hidden="true"
        />
        <span>
          {{
            checking
              ? `A IA está conferindo a conversa inteira (${seconds} s)`
              : checkFailed
                ? 'Sem a conferência da IA: confira cada dado com a conversa'
                : 'Conversa conferida pela IA'
          }}
        </span>
        <button
          v-if="checking"
          type="button"
          class="doc-check__skip"
          @click="maker.skip()"
        >
          Seguir sem esperar
        </button>
      </p>
    </div>

    <p v-if="several > 1" class="doc-check__alert" role="alert">
      <span class="i-lucide-triangle-alert size-4" aria-hidden="true" />
      <span>
        Este WhatsApp já tem {{ several }} fretes em andamento no hub. Se o
        contrato é de um deles, feche aqui e abra pela trilha do frete certo.
        Seguindo, um frete novo é criado.
      </span>
    </p>

    <DocPapers :type="type" :maker="maker" @driver="emit('driver')" />

    <section v-for="group in groups" :key="group.key" class="doc-check__group">
      <header>
        <h3>
          <span class="size-4" :class="group.icon" aria-hidden="true" />
          {{ group.title }}
        </h3>
        <button
          v-if="group.key === 'driver'"
          type="button"
          class="fin-btn is-soft"
          @click="emit('driver')"
        >
          {{ form.driverName ? 'Trocar motorista' : 'Colocar motorista' }}
        </button>
      </header>
      <p
        v-if="group.check === 'services' && checks.services"
        class="doc-check__note"
      >
        {{ checkNote(checks.services) }}
      </p>
      <div class="doc-check__card">
        <DocField
          v-for="field in group.fields"
          :key="field.key"
          :field="field"
          :value="form[field.key]"
          :problem="problemOf(type, field, form)"
          :required="Boolean(field.required?.includes(type))"
          :check="checks[field.key] || null"
          :hint="checkNote(checks[field.key])"
          :changed="isChanged(field.key)"
          :mine="touched.has(field.key)"
          :before="before(field)"
          :reading="isRead(field.key) && !form[field.key]"
          @change="maker.edit(field.key, $event)"
          @undo="maker.undo(field.key)"
        />
      </div>
    </section>
  </div>
</template>

<style scoped>
.doc-check {
  display: grid;
  gap: 1.125rem;
}

.doc-check__group {
  min-width: 0;
}

.doc-check__group > header {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  align-items: center;
  justify-content: space-between;
  min-height: 2rem;
  padding: 0 0.25rem 0.375rem;
}

.doc-check__group h3 {
  display: flex;
  white-space: nowrap;
  gap: 0.5rem;
  align-items: center;
  margin: 0;
  font-size: 0.875rem;
  font-weight: 650;
  color: var(--f-ink);
}

.doc-check__card {
  overflow: hidden;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
  container-type: inline-size;
}

.doc-check__note {
  margin: 0 0.25rem 0.5rem;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.doc-check__reading {
  display: grid;
  gap: 0.375rem;
  padding: 0.75rem 0.875rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.doc-check__reading p,
.doc-check__alert {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.doc-check__reading p > span:first-child,
.doc-check__alert > span:first-child {
  flex: 0 0 auto;
}

.doc-check__reading .is-done > span:first-child {
  color: var(--f-sage);
}

.doc-check__reading .is-failed {
  color: var(--f-amber);
}

.doc-check__skip {
  flex: 0 0 auto;
  padding: 0;
  margin-left: auto;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-accent);
  background: none;
  border: 0;
}

.doc-check__alert {
  align-items: flex-start;
  padding: 0.75rem 0.875rem;
  color: var(--f-amber);
  background: var(--f-amber-soft);
  border-radius: 1rem;
}
</style>
