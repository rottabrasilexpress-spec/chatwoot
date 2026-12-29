<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, ref } from 'vue';
import PdfPages from 'dashboard/components-next/message/chips/PdfPages.vue';
import PaperThumb from './PaperThumb.vue';
import { DOC_TYPES, brDay } from './docFields';
import {
  compareField,
  isPicture,
  paperIcon,
  paperState,
  paperTitle,
} from './docPapers';

// The papers that go with the document: each one shown, with what was read on
// it beside what is registered. The same place takes a new paper.
const props = defineProps({
  type: { type: String, required: true },
  maker: { type: Object, required: true },
});
const emit = defineEmits(['driver']);

const {
  chatFiles,
  excluded,
  form,
  isDraft,
  papers,
  review,
  searching,
  working,
} = props.maker;
const canAttach = computed(
  () =>
    (Boolean(review.value) || isDraft.value) && props.type !== 'service_order'
);
const place = computed(() => {
  const name = DOC_TYPES[props.type].name.toLowerCase();
  return props.type === 'service_order'
    ? ['da', 'na', name]
    : ['do', 'no', name];
});

const STATE = {
  waiting: { text: 'Na fila para ler', icon: 'i-lucide-clock-3' },
  reading: { text: 'Lendo o documento', icon: 'i-lucide-scan-text' },
  failed: { text: 'Leitura não terminou', icon: 'i-lucide-circle-alert' },
  read: { text: 'Lido', icon: 'i-lucide-circle-check' },
  same: { text: 'Igual ao cadastro', icon: 'i-lucide-circle-check' },
  empty: { text: 'Falta no cadastro', icon: 'i-lucide-circle-alert' },
  differs: { text: 'Diferente do cadastro', icon: 'i-lucide-circle-alert' },
};
const cards = computed(() =>
  papers.value.map(paper => {
    const state = paperState(paper, form);
    return {
      ...paper,
      state,
      title: paperTitle(paper),
      out: excluded.value.includes(paper.id),
      rows: (paper.reading?.fields || []).map(field => ({
        ...field,
        shown: /^\d{4}-\d{2}-\d{2}/.test(field.value)
          ? brDay(field.value)
          : field.value,
        state: compareField(field.key, field.value, form),
      })),
    };
  })
);

const askText = computed(() => {
  if (searching.value) return 'Procurando o documento na conversa…';
  if (!cards.value.some(card => card.who === 'customer'))
    return 'Falta o documento do cliente';
  return isDraft.value
    ? 'Trocar o documento do cliente'
    : 'Pôr outro documento do cliente';
});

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

// The paper in full, over the window.
const open = ref(null);
const openPdf = ref(null);
const openFailed = ref(false);
const viewer = ref(null);
let opener = null;
const show = async (paper, event) => {
  if (!paper.url) return;
  opener = event.currentTarget;
  open.value = paper;
  openPdf.value = null;
  openFailed.value = false;
  nextTick(() => viewer.value?.focus());
  if (isPicture(paper)) return;
  try {
    const answer = await fetch(paper.url);
    if (!answer.ok) throw new Error('file');
    const blob = await answer.blob();
    if (open.value?.id === paper.id) openPdf.value = blob;
  } catch {
    openFailed.value = true;
  }
};
const hide = () => {
  open.value = null;
  opener?.focus();
};
</script>

<template>
  <section
    class="papers"
    :class="{ 'is-dropping': dropping }"
    @dragover.prevent="dropping = canAttach"
    @dragleave.self="dropping = false"
    @drop.prevent="attachChosen($event.dataTransfer?.files)"
  >
    <header>
      <h3>
        <span class="i-lucide-scan-text size-4" aria-hidden="true" />
        Documentos e o que foi lido
      </h3>
    </header>

    <ul class="papers__list">
      <li
        v-for="card in cards"
        :key="card.id"
        class="paper"
        :class="[`is-${card.state}`, { 'is-out': card.out }]"
      >
        <button
          type="button"
          class="paper__image"
          :disabled="!card.url"
          :aria-label="`Ver ${card.title} em tamanho grande`"
          @click="show(card, $event)"
        >
          <PaperThumb :paper="card" />
          <span
            v-if="card.state === 'reading'"
            class="paper__scan"
            aria-hidden="true"
          />
          <span v-else-if="card.url" class="paper__zoom" aria-hidden="true">
            <span class="i-lucide-maximize-2 size-3.5" />
          </span>
        </button>
        <div class="paper__data">
          <div class="paper__head">
            <strong>{{ card.title }}</strong>
            <span class="paper__state" aria-live="polite">
              <span
                class="size-3.5"
                :class="STATE[card.state].icon"
                aria-hidden="true"
              />
              {{ STATE[card.state].text }}
            </span>
          </div>
          <dl v-if="card.rows.length">
            <div
              v-for="row in card.rows"
              :key="row.key"
              :class="`is-${row.state}`"
            >
              <dt>{{ row.label }}</dt>
              <dd>
                <span>{{ row.shown }}</span>
                <span
                  v-if="row.state === 'same'"
                  class="i-lucide-check size-3.5"
                  role="img"
                  aria-label="Igual ao cadastro"
                />
                <button
                  v-else-if="['differs', 'empty'].includes(row.state)"
                  type="button"
                  class="fin-btn is-soft"
                  @click="maker.useRead(row.key, row.value)"
                >
                  {{ row.state === 'empty' ? 'Preencher' : 'Usar este' }}
                </button>
              </dd>
            </div>
          </dl>
          <div
            v-else-if="['reading', 'waiting'].includes(card.state)"
            class="paper__wait"
            aria-hidden="true"
          >
            <span /><span /><span />
          </div>
          <p v-for="note in card.reading?.notes || []" :key="note">
            {{ note }}
          </p>
          <button
            v-if="card.state === 'failed' && !card.draft"
            type="button"
            class="fin-btn is-soft paper__again"
            @click="maker.readPaper(card.id)"
          >
            Ler de novo
          </button>
          <label v-if="!card.draft" class="paper__goes">
            <input
              type="checkbox"
              role="switch"
              :checked="!card.out"
              @change="maker.toggleFile(card.id)"
            />
            {{
              card.out
                ? `Fica fora ${place[0]} ${place[2]}`
                : `Vai junto ${place[1]} ${place[2]}`
            }}
          </label>
          <p v-else class="paper__goes">
            Vai junto {{ place[1] }} {{ place[2] }}
          </p>
        </div>
      </li>

      <li v-if="working === 'attach'" class="paper is-reading">
        <span class="paper__image">
          <span class="i-lucide-file-text size-7" aria-hidden="true" />
          <span class="paper__scan" aria-hidden="true" />
        </span>
        <div class="paper__data">
          <div class="paper__head">
            <strong>Documento novo</strong>
            <span class="paper__state" aria-live="polite">
              <span class="i-lucide-scan-text size-3.5" aria-hidden="true" />
              Lendo e guardando
            </span>
          </div>
          <div class="paper__wait" aria-hidden="true">
            <span /><span /><span />
          </div>
        </div>
      </li>

      <li v-else-if="canAttach" class="paper-new">
        <span class="i-lucide-file-plus-2 size-6" aria-hidden="true" />
        <p>
          <strong>{{ askText }}</strong>
          Arraste a foto ou o PDF para cá. Os dados são lidos na hora.
        </p>
        <div>
          <button
            type="button"
            class="fin-btn is-soft"
            @click="fileInput.click()"
          >
            Escolher arquivo
          </button>
          <button
            type="button"
            class="fin-btn is-soft"
            :aria-expanded="picking"
            @click="pick"
          >
            Pegar da conversa
          </button>
        </div>
        <input
          ref="fileInput"
          class="hidden"
          type="file"
          accept="application/pdf,image/jpeg,image/png,image/webp"
          aria-label="Documento do cliente"
          @change="attachChosen($event.target.files)"
        />
      </li>
    </ul>

    <div v-if="picking && working !== 'attach'" class="papers__pick">
      <p v-if="!chatFiles">Procurando na conversa…</p>
      <p v-else-if="!chatFiles.length">
        O cliente ainda não mandou foto nem PDF nesta conversa.
      </p>
      <template v-else>
        <p>Qual destes é o documento do cliente?</p>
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
              <img v-if="file.thumb" :src="file.thumb" alt="" loading="lazy" />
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
    <p v-if="type !== 'contract'" class="papers__driver">
      Os documentos do motorista entram pelo cadastro dele.
      <button type="button" class="fin-btn is-plain" @click="emit('driver')">
        Trocar ou completar
      </button>
    </p>

    <div
      v-if="open"
      ref="viewer"
      class="paper-view"
      role="dialog"
      aria-modal="true"
      :aria-label="open.title"
      tabindex="-1"
      @keydown.esc.stop="hide"
      @click.self="hide"
    >
      <header>
        <span class="size-4" :class="paperIcon(open)" aria-hidden="true" />
        <strong>{{ open.title }}</strong>
        <button type="button" class="fin-btn" @click="hide">Fechar</button>
      </header>
      <img v-if="isPicture(open)" :src="open.url" :alt="open.title" />
      <PdfPages v-else-if="openPdf" :blob="openPdf" />
      <p v-else>
        {{ openFailed ? 'O documento não abriu agora.' : 'Abrindo…' }}
      </p>
    </div>
  </section>
</template>

<style scoped>
.papers {
  min-width: 0;
}

.papers > header {
  padding: 0 0.25rem 0.5rem;
}

.papers h3 {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  margin: 0;
  font-size: 0.875rem;
  font-weight: 650;
}

.papers__list {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 21rem), 1fr));
  gap: 0.75rem;
  padding: 0;
  margin: 0;
  list-style: none;
}

.paper {
  display: grid;
  grid-template-columns: 6.5rem minmax(0, 1fr);
  gap: 0.875rem;
  padding: 0.75rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.paper__image {
  position: relative;
  display: grid;
  height: 8.5rem;
  padding: 0;
  overflow: hidden;
  color: var(--f-ink-3);
  background: var(--f-field);
  border: 0;
  border-radius: 0.625rem;
  opacity: 1;
  place-items: center;
}

.paper__zoom {
  position: absolute;
  right: 0.375rem;
  bottom: 0.375rem;
  display: grid;
  width: 1.625rem;
  height: 1.625rem;
  color: #fff;
  background: rgb(20 16 12 / 0.62);
  border-radius: 999px;
  place-items: center;
}

.paper__scan {
  position: absolute;
  inset: 0;
  background: linear-gradient(
    180deg,
    transparent 38%,
    rgb(var(--rotta-accent-rgb, 176 98 58) / 0.34) 50%,
    transparent 62%
  );
  animation: paper-scan 1.7s cubic-bezier(0.77, 0, 0.175, 1) infinite alternate;
}

@keyframes paper-scan {
  from {
    transform: translateY(-46%);
  }

  to {
    transform: translateY(46%);
  }
}

.paper.is-out .paper__image,
.paper.is-out dl {
  opacity: 0.45;
}

.paper__data {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  min-width: 0;
}

.paper__head strong {
  display: block;
  font-size: 0.875rem;
  font-weight: 650;
}

.paper__state {
  display: inline-flex;
  gap: 0.25rem;
  align-items: center;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.is-same > .paper__data .paper__state,
.is-read > .paper__data .paper__state {
  color: var(--f-sage);
}

.is-differs > .paper__data .paper__state,
.is-empty > .paper__data .paper__state,
.is-failed > .paper__data .paper__state {
  color: var(--f-amber);
}

.paper dl {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(8.5rem, 1fr));
  gap: 0.375rem 0.5rem;
  margin: 0;
}

.paper dl > div {
  min-width: 0;
}

.paper dl > div:first-child {
  grid-column: 1 / -1;
}

.paper dt {
  font-size: 0.6875rem;
  font-weight: 500;
  line-height: 1.3;
  color: var(--f-ink-2);
}

.paper dd {
  display: flex;
  gap: 0.25rem;
  align-items: center;
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 550;
  line-height: 1.35;
}

.paper dd > span:last-child:not(:first-child) {
  flex: 0 0 auto;
}

/* The button always sits under the value it replaces. */
.paper dl .is-differs dd,
.paper dl .is-empty dd {
  display: grid;
  justify-items: start;
}

.paper dd > span:first-child {
  min-width: 0;
  overflow-wrap: anywhere;
}

.paper dl .is-same dd > span:last-child {
  color: var(--f-sage);
}

.paper dl .is-differs dd > span:first-child {
  color: var(--f-amber);
}

.paper dd .fin-btn {
  min-height: 1.625rem;
  padding: 0.125rem 0.625rem;
  font-size: 0.75rem;
}

.paper p {
  margin: 0;
  font-size: 0.75rem;
  line-height: 1.4;
  color: var(--f-ink-2);
}

.paper__again {
  align-self: flex-start;
}

.paper__goes {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  margin: auto 0 0 !important;
  font-size: 0.75rem;
  font-weight: 500;
  color: var(--f-ink-2);
}

.paper__goes input {
  flex: 0 0 auto;
  width: 1rem !important;
  height: 1rem !important;
  margin: 0 !important;
  accent-color: #35865f;
}

.paper__wait {
  display: grid;
  gap: 0.5rem;
}

.paper__wait span {
  height: 0.75rem;
  background: var(--f-field);
  border-radius: 999px;
  animation: paper-wait 1.2s ease-in-out infinite alternate;
}

.paper__wait span:nth-child(2) {
  width: 70%;
}

.paper__wait span:nth-child(3) {
  width: 45%;
}

@keyframes paper-wait {
  to {
    opacity: 0.45;
  }
}

.paper-new {
  display: grid;
  gap: 0.5rem;
  align-content: center;
  min-height: 10rem;
  padding: 1rem;
  color: var(--f-ink-2);
  text-align: center;
  border: 1.5px dashed var(--f-line);
  border-radius: 1rem;
  justify-items: center;
}

.paper-new p {
  max-width: 17rem;
  margin: 0;
  font-size: 0.75rem;
  line-height: 1.45;
}

.paper-new strong {
  display: block;
  font-size: 0.8125rem;
  color: var(--f-ink);
}

.paper-new > div {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  justify-content: center;
}

.is-dropping .paper-new {
  background: var(--f-accent-soft);
  border-color: var(--f-accent);
}

.papers__driver {
  display: flex;
  flex-wrap: wrap;
  gap: 0 0.25rem;
  align-items: center;
  margin: 0.5rem 0.25rem 0;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.papers__driver .fin-btn {
  font-size: 0.75rem;
  color: var(--f-accent);
}

.papers__pick {
  padding: 0.75rem 0.875rem;
  margin-top: 0.75rem;
  background: var(--f-field);
  border-radius: 1rem;
}

.papers__pick p {
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.papers__pick ul {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(5.5rem, 1fr));
  gap: 0.5rem;
  padding: 0;
  margin: 0.625rem 0 0;
  list-style: none;
}

.papers__pick li button {
  display: grid;
  gap: 0.25rem;
  width: 100%;
  padding: 0.375rem;
  color: var(--f-ink-2);
  background: var(--f-card);
  border: 0;
  border-radius: 0.75rem;
  place-items: center;
}

.papers__pick img {
  width: 100%;
  height: 4rem;
  object-fit: cover;
  border-radius: 0.5rem;
}

.papers__pick li button > span {
  height: 4rem;
}

.paper-view {
  position: absolute;
  inset: 0;
  z-index: 5;
  display: flex;
  flex-direction: column;
  background: var(--f-paper);
  outline: none;
}

.paper-view header {
  display: flex;
  flex: 0 0 auto;
  gap: 0.5rem;
  align-items: center;
  padding: 0.625rem 1rem;
  font-size: 0.875rem;
  border-bottom: 1px solid var(--f-line);
}

.paper-view header strong {
  flex: 1 1 auto;
  min-width: 0;
}

.paper-view > img {
  flex: 1 1 auto;
  min-height: 0;
  padding: 1rem;
  object-fit: contain;
}

.paper-view > p {
  margin: auto;
  font-size: 0.875rem;
  color: var(--f-ink-2);
}

.paper-view > .rotta-pdf-pages {
  flex: 1 1 auto;
  min-height: 0;
}

@container (max-width: 30rem) {
  .paper {
    grid-template-columns: 5rem minmax(0, 1fr);
    gap: 0.75rem;
  }

  .paper__image {
    height: 6.75rem;
  }

  .paper dd .fin-btn,
  .paper-new .fin-btn {
    min-height: 2.25rem;
  }
}

@media (prefers-reduced-motion: reduce) {
  .paper__scan,
  .paper__wait span {
    animation: none;
  }
}
</style>
