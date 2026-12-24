<script setup>
import { computed, reactive, ref, watch } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ReportFiles from './ReportFiles.vue';
import RottaReportsAPI from 'dashboard/api/rottaReports';
import {
  KINDS,
  clearDraft,
  draft,
  fileProblem,
  keepDraft,
  kindOf,
  reportContext,
} from 'dashboard/helper/rottaReport';

// What the person writes, with photos and videos. Each file goes as soon as it
// is chosen, so sending the report at the end takes no time.
defineProps({
  // Photo and video of the screen, when the browser has it.
  capture: { type: Object, required: true },
});
const emit = defineEmits(['sent']);

const picker = ref(null);
const problem = ref('');
const sending = ref(false);
const dropping = ref(false);
const kind = computed(() => kindOf(draft.kind));
const waiting = computed(() =>
  draft.files.some(({ path, failed }) => !path && !failed)
);
const label = computed(() => {
  if (sending.value) return 'Enviando…';
  return waiting.value ? 'Esperando os arquivos…' : 'Enviar relato';
});

let saveTimer;
watch(
  () => [draft.kind, draft.message],
  () => {
    clearTimeout(saveTimer);
    saveTimer = setTimeout(keepDraft, 400);
    problem.value = '';
  }
);

const upload = async item => {
  Object.assign(item, { failed: false, progress: 0 });
  try {
    item.path = await RottaReportsAPI.upload(item.file, progress => {
      item.progress = progress;
    });
  } catch (error) {
    item.failed = true;
    problem.value =
      error.response?.data?.error || 'Um arquivo não foi. Tente de novo.';
  }
};
const add = files => {
  problem.value = '';
  [...files].forEach(file => {
    const wrong = fileProblem(file, draft.files.length);
    if (wrong) {
      problem.value = wrong;
      return;
    }
    const item = reactive({
      id: crypto.randomUUID(),
      file,
      name: file.name || 'Imagem colada',
      type: file.type,
      size: file.size,
      preview: URL.createObjectURL(file),
      progress: 0,
      path: '',
      failed: false,
    });
    draft.files.push(item);
    upload(item);
  });
};
const remove = item => {
  URL.revokeObjectURL(item.preview);
  draft.files = draft.files.filter(({ id }) => id !== item.id);
};
const onPick = event => {
  add(event.target.files);
  event.target.value = '';
};
const onPaste = event => {
  const files = event.clipboardData?.files || [];
  if (!files.length) return;
  event.preventDefault();
  add(files);
};
const onDrop = event => {
  dropping.value = false;
  add(event.dataTransfer?.files || []);
};

const send = async () => {
  if (sending.value || waiting.value) return;
  if (!draft.message.trim()) {
    problem.value = 'Escreva o que aconteceu antes de enviar.';
    return;
  }
  if (draft.files.some(({ failed }) => failed)) {
    problem.value = 'Um arquivo não foi. Tente de novo ou tire ele da lista.';
    return;
  }
  sending.value = true;
  try {
    const { data } = await RottaReportsAPI.create({
      kind: draft.kind,
      message: draft.message,
      files: draft.files.map(({ path, name, type, size }) => ({
        path,
        name,
        type,
        size,
      })),
      context: reportContext(),
    });
    clearDraft();
    emit('sent', data.report);
  } catch (error) {
    problem.value =
      error.response?.data?.error ||
      'O relato não foi enviado. O que você escreveu continua aqui: tente de novo.';
  } finally {
    sending.value = false;
  }
};

defineExpose({ add });
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <form
    class="rep-form"
    :class="{ 'is-dropping': dropping }"
    @submit.prevent="send"
    @paste="onPaste"
    @dragover.prevent="dropping = true"
    @dragleave.self="dropping = false"
    @drop.prevent="onDrop"
  >
    <fieldset class="rep-form__kinds">
      <legend class="sr-only">Tipo do relato</legend>
      <label
        v-for="item in KINDS"
        :key="item.key"
        :class="{ 'is-on': draft.kind === item.key }"
      >
        <input
          v-model="draft.kind"
          type="radio"
          name="report-kind"
          :value="item.key"
          class="sr-only"
        />
        <Icon :icon="item.icon" />
        {{ item.name }}
      </label>
    </fieldset>

    <label class="rep-form__text">
      <b>{{ kind.question }}</b>
      <textarea
        v-model="draft.message"
        class="fin-input"
        rows="8"
        :placeholder="kind.hint"
        :aria-invalid="Boolean(problem) && !draft.message.trim()"
      />
    </label>

    <section class="rep-form__files" aria-label="Fotos e vídeos">
      <b>Fotos e vídeos</b>
      <div class="rep-form__tools">
        <button type="button" class="fin-btn is-soft" @click="picker.click()">
          <Icon icon="i-lucide-paperclip" /> Anexar
        </button>
        <template v-if="capture.available">
          <button type="button" class="fin-btn" @click="capture.photo()">
            <Icon icon="i-lucide-camera" /> Fotografar a tela
          </button>
          <button type="button" class="fin-btn" @click="capture.record()">
            <Icon icon="i-lucide-video" /> Gravar a tela
          </button>
        </template>
        <input
          ref="picker"
          type="file"
          accept="image/*,video/*,application/pdf"
          multiple
          class="sr-only"
          tabindex="-1"
          aria-hidden="true"
          @change="onPick"
        />
      </div>
      <ReportFiles
        v-if="draft.files.length"
        :files="draft.files"
        editable
        @remove="remove"
        @retry="upload"
      />
      <p v-else class="rep-form__hint">
        Também dá para colar uma imagem ou arrastar o arquivo para cá. Até 50 MB
        cada.
      </p>
    </section>

    <footer class="rep-form__end">
      <p v-if="problem" class="rep-form__problem" role="alert">
        <Icon icon="i-lucide-circle-alert" />{{ problem }}
      </p>
      <p v-else class="rep-form__hint">
        A tela em que você estava vai junto, não precisa explicar.
      </p>
      <button
        type="submit"
        class="fin-btn is-main"
        :disabled="sending || waiting"
      >
        <Icon
          :icon="sending ? 'i-lucide-loader-circle' : 'i-lucide-send'"
          :class="{ 'animate-spin': sending }"
        />
        {{ label }}
      </button>
    </footer>
  </form>
</template>

<style scoped>
.rep-form {
  position: relative;
  display: flex;
  flex-direction: column;
  gap: 1.125rem;
  min-height: 100%;
  font-size: 0.875rem;
}

/* Where to let go of a file: the whole form. */
.rep-form.is-dropping::after {
  position: absolute;
  inset: -0.5rem;
  z-index: 2;
  pointer-events: none;
  content: '';
  background: var(--f-accent-soft);
  border: 2px dashed var(--f-accent);
  border-radius: 1rem;
}

.rep-form__kinds {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 0.5rem;
  min-width: 0;
  padding: 0;
  margin: 0;
  border: 0;
}

.rep-form__kinds label {
  display: flex;
  flex-direction: column;
  gap: 0.375rem;
  align-items: center;
  justify-content: center;
  min-height: 4.25rem;
  padding: 0.5rem 0.25rem;
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.2;
  color: var(--f-ink-2);
  text-align: center;
  cursor: pointer;
  background: var(--f-card);
  border-radius: 0.875rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
  transition:
    box-shadow 150ms ease,
    color 150ms ease,
    background-color 150ms ease;
}

.rep-form__kinds label > :deep(svg),
.rep-form__kinds label > span {
  width: 1.25rem;
  height: 1.25rem;
}

.rep-form__kinds .is-on {
  color: var(--f-accent);
  background: var(--f-accent-soft);
  box-shadow: inset 0 0 0 1.5px var(--f-accent);
}

.rep-form__kinds label:focus-within:has(:focus-visible) {
  outline: 2px solid var(--f-accent);
  outline-offset: 2px;
}

.rep-form__text {
  display: flex;
  flex: 1;
  flex-direction: column;
  gap: 0.375rem;
  margin: 0;
}

.rep-form b {
  font-weight: 600;
  color: var(--f-ink);
}

.rep-form textarea.fin-input.fin-input {
  flex: 1;
  min-height: 9rem;
  font-size: 0.875rem !important;
  line-height: 1.5;
  background: var(--f-card) !important;
  box-shadow: inset 0 0 0 0.5px var(--f-line) !important;
}

.rep-form__files {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
}

.rep-form__tools {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}

.rep-form__hint {
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.4;
  color: var(--f-ink-2);
}

.rep-form__end {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  justify-content: space-between;
}

.rep-form__end p {
  flex: 1;
  min-width: 0;
}

.rep-form__end .fin-btn {
  flex-shrink: 0;
  min-height: 2.375rem;
  padding-inline: 1.125rem;
}

.rep-form__problem {
  display: flex;
  gap: 0.375rem;
  align-items: flex-start;
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 550;
  line-height: 1.4;
  color: var(--f-brick);
}

.rep-form__problem > :first-child {
  flex-shrink: 0;
  width: 1rem;
  height: 1rem;
  margin-top: 0.0625rem;
}

@container (max-width: 24rem) {
  .rep-form__end {
    flex-direction: column;
    align-items: stretch;
  }
}

@media (pointer: coarse) {
  .rep-form .fin-btn.fin-btn {
    min-height: 2.75rem;
  }
}

/* iOS zooms into smaller letters. */
@media (max-width: 720px) {
  .rep-form textarea.fin-input.fin-input {
    font-size: 1rem !important;
  }
}
</style>
