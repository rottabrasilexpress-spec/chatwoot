<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import PdfPages from 'dashboard/components-next/message/chips/PdfPages.vue';

// Step 2: the PDF exactly as it goes out, and what has to be read before.
const props = defineProps({
  maker: { type: Object, required: true },
});
const emit = defineEmits(['current']);

const { accepted, identity, live, notices, pdf, preview, review } = props.maker;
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
      <PdfPages v-if="pdf" :key="preview.seal" :blob="pdf" />
    </div>
    <aside class="doc-pdf__side">
      <div class="doc-pdf__file">
        <p>
          <strong>{{ preview?.pages }} páginas</strong>
          <span>É este arquivo que vai para assinar, sem mudar nada.</span>
        </p>
        <button type="button" class="fin-btn" @click="download">
          <span class="i-lucide-download size-4" aria-hidden="true" />
          Baixar
        </button>
      </div>

      <div v-if="live" class="doc-pdf__notice is-stop" role="alert">
        <span class="i-lucide-send size-4" aria-hidden="true" />
        <span>
          {{ review.blockers.find(item => item.id === 'live').text }}
          <button
            type="button"
            class="fin-btn is-soft"
            @click="emit('current')"
          >
            Ver o que já foi enviado
          </button>
        </span>
      </div>

      <template v-else>
        <h3>Antes de enviar</h3>
        <div
          class="doc-pdf__notice"
          :class="{
            'is-good': identity.state === 'ok',
            'is-look': ['differs', 'failed'].includes(identity.state),
          }"
          aria-live="polite"
        >
          <span
            class="size-4"
            :class="
              identity.state === 'reading'
                ? 'i-lucide-loader-circle motion-safe:animate-spin'
                : identity.state === 'ok'
                  ? 'i-lucide-circle-check'
                  : 'i-lucide-circle-alert'
            "
            aria-hidden="true"
          />
          <span v-if="identity.state === 'reading'">
            Comparando o nome e o CPF com a foto do documento…
          </span>
          <span v-else-if="identity.state === 'ok'">
            Nome e CPF iguais aos do documento.
          </span>
          <span v-else-if="identity.state === 'differs'">
            {{ identity.details }}
            <button
              type="button"
              class="fin-btn is-soft"
              @click="maker.useIdentity()"
            >
              Usar o do documento
            </button>
            <label>
              <input
                type="checkbox"
                :checked="accepted.has('identity')"
                @change="toggle('identity')"
              />
              O cadastro está certo, manter
            </label>
          </span>
          <span v-else>
            Não deu para comparar com a foto do documento.
            <label>
              <input
                type="checkbox"
                :checked="accepted.has('identity')"
                @change="toggle('identity')"
              />
              Conferi o nome e o CPF
            </label>
          </span>
        </div>
        <label
          v-for="notice in notices"
          :key="notice.id"
          class="doc-pdf__notice"
          :class="accepted.has(notice.id) ? 'is-good' : 'is-look'"
        >
          <input
            type="checkbox"
            :checked="accepted.has(notice.id)"
            @change="toggle(notice.id)"
          />
          <span>
            {{ notice.text }}
            <small>
              {{
                accepted.has(notice.id) ? 'Conferido' : 'Marque se está certo'
              }}
            </small>
          </span>
        </label>
        <p
          v-if="!notices.length && identity.state === 'ok'"
          class="doc-pdf__ok"
        >
          Tudo certo com os dados. Leia o PDF e siga.
        </p>
      </template>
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
  gap: 0.625rem;
  min-width: 0;
}

.doc-pdf__side h3 {
  margin: 0.375rem 0 0;
  font-size: 0.875rem;
  font-weight: 650;
}

.doc-pdf__file {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  justify-content: space-between;
}

.doc-pdf__file p {
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.doc-pdf__file strong {
  display: block;
  color: var(--f-ink);
}

.doc-pdf__file button {
  flex: 0 0 auto;
}

.doc-pdf__notice {
  display: flex;
  gap: 0.625rem;
  align-items: flex-start;
  padding: 0.75rem 0.875rem;
  margin: 0;
  overflow-wrap: anywhere;
  font-size: 0.8125rem;
  line-height: 1.45;
  color: var(--f-ink);
  background: var(--f-field);
  border-radius: 0.875rem;
}

.doc-pdf__notice > span:first-child {
  flex: 0 0 auto;
  margin-top: 0.125rem;
}

.doc-pdf__notice > span:last-child {
  min-width: 0;
}

.doc-pdf__notice small,
.doc-pdf__notice label {
  display: block;
  margin: 0.25rem 0 0;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.doc-pdf__notice label {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  margin-top: 0.625rem;
  font-size: 0.8125rem;
  color: var(--f-ink);
}

.doc-pdf__notice .fin-btn {
  display: flex;
  margin-top: 0.5rem;
}

.doc-pdf__notice.is-look {
  background: var(--f-amber-soft);
}

.doc-pdf__notice.is-good {
  background: var(--f-sage-soft);
}

.doc-pdf__notice.is-good > span:first-child {
  color: var(--f-sage);
}

.doc-pdf__notice.is-look > span:first-child {
  color: var(--f-amber);
}

.doc-pdf__notice.is-stop {
  background: var(--f-amber-soft);
}

.doc-pdf__notice input {
  flex: 0 0 auto;
  width: 1.125rem !important;
  height: 1.125rem !important;
  margin: 0.0625rem 0 0 !important;
  accent-color: #35865f;
}

.doc-pdf__ok {
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

@container (min-width: 46rem) {
  .doc-pdf {
    grid-template-columns: minmax(0, 1fr) 19rem;
  }

  .doc-pdf__paper {
    height: 100%;
  }

  .doc-pdf__side {
    overflow-y: auto;
  }
}
</style>
