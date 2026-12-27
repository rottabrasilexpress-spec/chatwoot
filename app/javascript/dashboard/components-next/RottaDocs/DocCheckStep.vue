<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import DocField from './DocField.vue';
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
  chatFiles,
  checkFailed,
  checking,
  checks,
  draftFiles,
  excluded,
  form,
  isNew,
  known,
  readNotes,
  reading,
  review,
  seconds,
  several,
  stored,
  touched,
  working,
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

const files = computed(() => review.value?.files || []);
const WHO = { customer: 'Cliente', driver: 'Motorista' };
const fileNote = file =>
  excluded.value.includes(file.id)
    ? `${WHO[file.who]}, fica fora deste documento`
    : WHO[file.who];
const picking = ref(false);
const pick = () => {
  picking.value = !picking.value;
  if (picking.value) props.maker.loadChatFiles();
};
const attach = async file => {
  await props.maker.attach({ message_id: file.message_id });
  picking.value = false;
};
const fileInput = ref(null);
const dropping = ref(false);
const canAttach = computed(
  () => Boolean(review.value) && props.type !== 'service_order'
);
const attachChosen = async list => {
  const [file] = list || [];
  dropping.value = false;
  if (!file || !canAttach.value) return;
  await props.maker.attachFile(file);
  if (fileInput.value) fileInput.value.value = '';
};
const day = value =>
  new Date(value).toLocaleDateString('pt-BR', {
    day: '2-digit',
    month: '2-digit',
  });
</script>

<template>
  <div class="doc-check">
    <div
      v-if="checking || checkFailed || reading"
      class="doc-check__reading"
      aria-live="polite"
    >
      <p v-if="reading" :class="`is-${reading}`">
        <span
          class="size-4"
          :class="
            reading === 'reading'
              ? 'i-lucide-loader-circle motion-safe:animate-spin'
              : reading === 'done'
                ? 'i-lucide-circle-check'
                : 'i-lucide-circle-alert'
          "
          aria-hidden="true"
        />
        <span>
          {{
            reading === 'reading'
              ? 'Lendo o documento do cliente'
              : reading === 'done'
                ? 'Documento do cliente lido'
                : 'O documento do cliente não deu para ler'
          }}
        </span>
      </p>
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
      <p v-for="note in readNotes" :key="note" class="is-failed">
        <span class="i-lucide-circle-alert size-4" aria-hidden="true" />
        <span>{{ note }}</span>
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

    <section
      class="doc-check__group"
      :class="{ 'is-dropping': dropping }"
      @dragover.prevent="dropping = canAttach"
      @dragleave.self="dropping = false"
      @drop.prevent="attachChosen($event.dataTransfer?.files)"
    >
      <header>
        <h3>
          <span class="i-lucide-paperclip size-4" aria-hidden="true" />
          Documentos que vão junto
        </h3>
        <div v-if="canAttach" class="doc-check__add">
          <button
            type="button"
            class="fin-btn is-soft"
            :aria-expanded="picking"
            @click="pick"
          >
            Pegar da conversa
          </button>
          <button
            type="button"
            class="fin-btn is-soft"
            :disabled="Boolean(working)"
            @click="fileInput.click()"
          >
            Escolher arquivo
          </button>
          <input
            ref="fileInput"
            class="hidden"
            type="file"
            accept="application/pdf,image/jpeg,image/png,image/webp"
            aria-label="Documento do cliente"
            @change="attachChosen($event.target.files)"
          />
        </div>
      </header>
      <p
        v-if="working === 'attach'"
        class="doc-check__saving"
        aria-live="polite"
      >
        <span
          class="i-lucide-loader-circle size-4 motion-safe:animate-spin"
          aria-hidden="true"
        />
        Lendo e guardando o documento do cliente…
      </p>
      <div v-if="picking" class="doc-check__pick">
        <p v-if="!chatFiles">Procurando na conversa…</p>
        <p v-else-if="!chatFiles.length">
          O cliente ainda não mandou foto nem PDF nesta conversa.
        </p>
        <template v-else>
          <p>Escolha o documento do cliente. Ele fica guardado no hub.</p>
          <ul>
            <li
              v-for="file in chatFiles"
              :key="`${file.message_id}-${file.name}`"
            >
              <button
                type="button"
                :disabled="Boolean(working)"
                @click="attach(file)"
              >
                <img
                  v-if="file.thumb"
                  :src="file.thumb"
                  alt=""
                  loading="lazy"
                />
                <span
                  v-else
                  class="i-lucide-file-text size-6"
                  aria-hidden="true"
                />
                <small>{{ day(file.at) }}</small>
              </button>
            </li>
          </ul>
        </template>
      </div>
      <div class="doc-check__card">
        <p v-if="!files.length && !draftFiles.length" class="doc-check__empty">
          Nenhum documento anexado.
        </p>
        <p v-for="file in draftFiles" :key="file.name" class="doc-check__file">
          <span class="i-lucide-id-card size-5" aria-hidden="true" />
          <span>
            <strong>Documento que o cliente mandou</strong>
            <small>Vai para o hub e entra no fim do contrato</small>
          </span>
        </p>
        <label v-for="file in files" :key="file.id" class="doc-check__file">
          <span class="i-lucide-id-card size-5" aria-hidden="true" />
          <span>
            <strong>{{ file.name }}</strong>
            <small> {{ fileNote(file) }}</small>
          </span>
          <a
            v-if="file.url"
            :href="file.url"
            target="_blank"
            rel="noopener noreferrer"
            >Ver</a
          >
          <input
            type="checkbox"
            :checked="!excluded.includes(file.id)"
            :aria-label="`Anexar ${file.name}`"
            @change="maker.toggleFile(file.id)"
          />
        </label>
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

.doc-check__file {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  padding: 0.625rem 0.875rem;
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.doc-check__file + .doc-check__file {
  box-shadow: inset 0 1px 0 var(--f-line);
}

.doc-check__file > span:nth-child(2) {
  flex: 1 1 auto;
  min-width: 0;
}

.doc-check__file strong {
  display: block;
  overflow: hidden;
  font-weight: 600;
  color: var(--f-ink);
  text-overflow: ellipsis;
  white-space: nowrap;
}

.doc-check__file small {
  font-size: 0.75rem;
}

.doc-check__file a {
  padding: 0.375rem;
  font-weight: 600;
  color: var(--f-accent);
}

.doc-check__file input {
  flex: 0 0 auto;
  width: 1.125rem !important;
  height: 1.125rem !important;
  margin: 0 !important;
  accent-color: #35865f;
}

.doc-check__empty {
  padding: 0.75rem 0.875rem;
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.doc-check__add {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  justify-content: flex-end;
}

.doc-check__saving {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  margin: 0;
  padding: 0 0.25rem 0.5rem;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.doc-check__group.is-dropping .doc-check__card {
  outline: 2px dashed var(--f-accent, currentcolor);
  outline-offset: -2px;
}

.doc-check__pick {
  padding: 0.75rem 0.875rem;
  margin-bottom: 0.5rem;
  background: var(--f-field);
  border-radius: 1rem;
}

.doc-check__pick p {
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.doc-check__pick ul {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(5.5rem, 1fr));
  gap: 0.5rem;
  padding: 0;
  margin: 0.625rem 0 0;
  list-style: none;
}

.doc-check__pick li button {
  display: grid;
  gap: 0.25rem;
  width: 100%;
  padding: 0.375rem;
  place-items: center;
  color: var(--f-ink-2);
  background: var(--f-card);
  border: 0;
  border-radius: 0.75rem;
}

.doc-check__pick img {
  width: 100%;
  height: 4rem;
  object-fit: cover;
  border-radius: 0.5rem;
}

.doc-check__pick li button > span {
  height: 4rem;
}
</style>
