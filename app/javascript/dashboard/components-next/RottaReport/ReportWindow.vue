<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import RottaWindow from '../RottaWindow/RottaWindow.vue';
import ReportForm from './ReportForm.vue';
import ReportList from './ReportList.vue';
import { useScreenCapture } from 'dashboard/composables/useScreenCapture';
import { closeReport, reportWindow } from 'dashboard/helper/rottaReport';

// "Relatar problema", over any screen of the chat: it opens beside the page, so
// the person sees what went wrong while writing.
const form = ref(null);
const sent = ref(null);
const capture = useScreenCapture({
  hide: () => {
    reportWindow.minimized = true;
  },
  show: () => {
    reportWindow.minimized = false;
  },
  onFile: file => form.value?.add([file]),
});

const TABS = [
  { key: 'new', name: 'Novo relato' },
  { key: 'list', name: 'Enviados' },
];
const isNew = computed(() => reportWindow.tab === 'new');
const go = async tab => {
  sent.value = null;
  reportWindow.tab = tab;
  await nextTick();
};
// The pill brings the window back, which ends the video.
watch(
  () => reportWindow.minimized,
  minimized => !minimized && capture.stop()
);
const clock = computed(() => {
  const { value } = capture.seconds;
  return `${Math.floor(value / 60)}:${String(value % 60).padStart(2, '0')}`;
});
const pill = computed(() =>
  capture.recording.value
    ? `Gravando ${clock.value}. Clique para parar`
    : 'Relatar problema'
);
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <RottaWindow
    v-model:minimized="reportWindow.minimized"
    label="Relatar problema"
    :pill="pill"
    :width="480"
    :height="680"
    :min-width="360"
    :min-height="460"
    :pill-slot="2"
    side
    storage-key="rotta_report_window"
    @close="closeReport"
  >
    <template #center>
      <div class="rep-tabs" role="tablist" aria-label="Relatar problema">
        <button
          v-for="tab in TABS"
          :key="tab.key"
          type="button"
          role="tab"
          :aria-selected="reportWindow.tab === tab.key"
          :class="{ 'is-on': reportWindow.tab === tab.key }"
          @click="go(tab.key)"
        >
          {{ tab.name }}
          <i v-if="tab.key === 'list' && reportWindow.unseen">
            {{ reportWindow.unseen }}
          </i>
        </button>
      </div>
    </template>
    <template #pill-icon>
      <Icon
        :icon="capture.recording.value ? 'i-lucide-square' : 'i-lucide-bug'"
        class="size-4"
      />
    </template>

    <div class="rep">
      <div v-if="sent" class="rep__sent" role="status">
        <span><Icon icon="i-lucide-check" /></span>
        <h2>Relato nº {{ sent.number }} enviado</h2>
        <p>
          Vamos olhar com calma. A resposta aparece aqui, em Enviados, e o chat
          avisa você.
        </p>
        <div>
          <button type="button" class="fin-btn is-soft" @click="go('list')">
            Ver enviados
          </button>
          <button type="button" class="fin-btn" @click="closeReport">
            Fechar
          </button>
        </div>
      </div>
      <!-- Kept alive: going to see an old one does not lose the files. -->
      <ReportForm
        v-show="isNew && !sent"
        ref="form"
        :capture="capture"
        @sent="sent = $event"
      />
      <ReportList v-if="!isNew" />
    </div>
  </RottaWindow>
</template>

<style scoped>
.rep {
  height: 100%;
  padding: 0 0.375rem;
}

.rep-tabs {
  display: inline-flex;
  gap: 0.125rem;
  padding: 0.1875rem;
  background: var(--f-field);
  border-radius: 0.75rem;
}

.rep-tabs button {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  min-height: 1.75rem;
  padding: 0 0.75rem;
  font-size: 0.8125rem;
  font-weight: 550;
  color: var(--f-ink-2);
  white-space: nowrap;
  background: transparent;
  border: 0;
  border-radius: 0.5625rem;
  transition:
    background-color 150ms ease,
    color 150ms ease;
}

.rep-tabs .is-on {
  color: var(--f-ink);
  background: var(--f-card);
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 1px 3px rgb(30 20 10 / 0.12);
}

.rep-tabs i {
  display: grid;
  place-items: center;
  min-width: 1.125rem;
  height: 1.125rem;
  padding: 0 0.25rem;
  font-size: 0.6875rem;
  font-style: normal;
  font-weight: 700;
  color: #fff;
  background: var(--rotta-accent-bottom, #a45730);
  border-radius: 999px;
}

.rep__sent {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  align-items: center;
  max-width: 22rem;
  padding: 4rem 0 2rem;
  margin: 0 auto;
  font-size: 0.875rem;
  line-height: 1.5;
  color: var(--f-ink-2);
  text-align: center;
}

.rep__sent > span {
  display: grid;
  place-items: center;
  width: 3.5rem;
  height: 3.5rem;
  font-size: 1.75rem;
  color: #fff;
  background: var(--f-sage-fill);
  border-radius: 999px;
}

.rep__sent h2 {
  margin: 0.5rem 0 0;
  font-size: 1.1875rem;
  font-weight: 700;
  letter-spacing: -0.015em;
  color: var(--f-ink);
}

.rep__sent p {
  margin: 0;
}

.rep__sent div {
  display: flex;
  gap: 0.5rem;
  margin-top: 0.75rem;
}

@media (pointer: coarse) {
  .rep-tabs button {
    min-height: 2.25rem;
  }

  .rep__sent .fin-btn.fin-btn {
    min-height: 2.75rem;
  }
}
</style>
