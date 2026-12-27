<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, ref } from 'vue';
import PdfPages from 'dashboard/components-next/message/chips/PdfPages.vue';
import { clientFirstName } from 'dashboard/helper/hubClientNotice';
import DocPeopleCheck from './DocPeopleCheck.vue';

// Step 2: the PDF exactly as it goes out, where each one signs, and what has
// to be read before.
const props = defineProps({
  type: { type: String, required: true },
  maker: { type: Object, required: true },
});
const emit = defineEmits(['current']);

const { accepted, live, notices, pdf, preview, review } = props.maker;
const pages = ref(null);
const marks = computed(() =>
  (preview.value?.signatures || []).map(mark => ({
    ...mark,
    label: `${clientFirstName(mark.name) || 'Quem assina'} assina aqui`,
  }))
);
const toggle = id =>
  accepted.has(id) ? accepted.delete(id) : accepted.add(id);
const download = () => {
  const url = URL.createObjectURL(pdf.value);
  const link = document.createElement('a');
  link.href = url;
  link.download = preview.value.file_name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 10000);
};
</script>

<template>
  <div class="doc-pdf">
    <div class="doc-pdf__paper">
      <PdfPages
        v-if="pdf"
        ref="pages"
        :key="preview.seal"
        :blob="pdf"
        :marks="marks"
      />
    </div>
    <aside class="doc-pdf__side">
      <div v-if="live" class="doc-pdf__stop" role="alert">
        <span class="i-lucide-send size-4" aria-hidden="true" />
        <p>{{ review.blockers.find(item => item.id === 'live').text }}</p>
        <button type="button" class="fin-btn is-main" @click="emit('current')">
          Ver o que já foi enviado
        </button>
      </div>

      <template v-else>
        <section>
          <h3>Quem assina</h3>
          <DocPeopleCheck :type="type" :maker="maker" />
        </section>
        <section v-if="notices.length">
          <h3>Leia antes de enviar</h3>
          <div class="doc-pdf__card">
            <label
              v-for="notice in notices"
              :key="notice.id"
              :class="{ 'is-read': accepted.has(notice.id) }"
            >
              <input
                type="checkbox"
                :checked="accepted.has(notice.id)"
                @change="toggle(notice.id)"
              />
              <span>{{ notice.text }}</span>
            </label>
          </div>
        </section>
      </template>

      <section>
        <h3>O arquivo</h3>
        <div class="doc-pdf__card">
          <button
            v-for="(mark, index) in marks"
            :key="mark.role"
            type="button"
            @click="pages?.goToMark(index)"
          >
            <span class="i-lucide-signature size-4" aria-hidden="true" />
            <span>
              Onde {{ clientFirstName(mark.name) || 'a pessoa' }} assina
              <small>Página {{ mark.page }}</small>
            </span>
            <span class="i-lucide-chevron-right size-4" aria-hidden="true" />
          </button>
          <button type="button" @click="download">
            <span class="i-lucide-download size-4" aria-hidden="true" />
            <span>
              Baixar o PDF
              <small>{{ preview?.pages }} páginas, igual ao que vai</small>
            </span>
          </button>
        </div>
      </section>
    </aside>
  </div>
</template>

<style scoped>
.doc-pdf {
  display: grid;
  gap: 1rem;
  height: 100%;
}

.doc-pdf__paper {
  min-width: 0;
  height: 60vh;
  overflow: hidden;
  background: var(--f-field);
  border-radius: 1rem;
}

.doc-pdf__side {
  display: flex;
  flex-direction: column;
  gap: 1.125rem;
  min-width: 0;
  scrollbar-width: thin;
}

.doc-pdf__side h3 {
  margin: 0 0 0.5rem 0.25rem;
  font-size: 0.875rem;
  font-weight: 650;
}

.doc-pdf__stop {
  display: grid;
  gap: 0.625rem;
  padding: 0.875rem;
  color: var(--f-amber);
  background: var(--f-amber-soft);
  border-radius: 1rem;
}

.doc-pdf__stop p {
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink);
}

.doc-pdf__card {
  overflow: hidden;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.doc-pdf__card > label,
.doc-pdf__card > button {
  display: flex;
  gap: 0.625rem;
  align-items: flex-start;
  width: 100%;
  padding: 0.75rem;
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 450;
  line-height: 1.45;
  color: var(--f-ink);
  text-align: left;
  overflow-wrap: anywhere;
  border-radius: 0;
  background: none;
  border: 0;
}

.doc-pdf__card > * + * {
  box-shadow: inset 0 1px 0 var(--f-line);
}

.doc-pdf__card > label {
  background: var(--f-amber-soft);
}

.doc-pdf__card > label.is-read {
  color: var(--f-ink-2);
  background: none;
}

.doc-pdf__card input {
  flex: 0 0 auto;
  width: 1.125rem !important;
  height: 1.125rem !important;
  margin: 0.0625rem 0 0 !important;
  accent-color: #35865f;
}

.doc-pdf__card > button {
  align-items: center;
}

.doc-pdf__card > button > span:first-child {
  flex: 0 0 auto;
  color: var(--f-accent);
}

.doc-pdf__card > button > span:nth-child(2) {
  flex: 1 1 auto;
  min-width: 0;
  font-weight: 550;
}

.doc-pdf__card > button > span:nth-child(3) {
  color: var(--f-ink-3);
}

.doc-pdf__card small {
  display: block;
  font-size: 0.75rem;
  font-weight: 450;
  color: var(--f-ink-2);
}

@container (min-width: 46rem) {
  .doc-pdf {
    grid-template-columns: minmax(0, 1fr) 20rem;
  }

  .doc-pdf__paper {
    height: 100%;
  }

  .doc-pdf__side {
    padding: 1px 1px 1rem;
    overflow-y: auto;
  }
}
</style>
