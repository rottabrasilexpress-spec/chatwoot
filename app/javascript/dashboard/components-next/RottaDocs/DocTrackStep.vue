<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import { DOC_TYPES, SEND_STEPS } from './docFields';

// Step 4: ClickSign's steps as they happen and what comes next.
const props = defineProps({
  type: { type: String, required: true },
  maker: { type: Object, required: true },
});

const { options, progress, review, slow, stepDone } = props.maker;
const failed = computed(() => Boolean(progress.value?.error));
const done = computed(() => progress.value?.job === 'completed');
const retrying = computed(
  () => !failed.value && Number(progress.value?.attempts) > 1 && !done.value
);
const title = computed(() => {
  const { name } = DOC_TYPES[props.type];
  if (done.value)
    return props.type === 'service_order'
      ? `${name} enviada`
      : `${name} enviado`;
  if (failed.value) return 'O envio parou';
  if (slow.value) return 'Ainda enviando';
  return 'Enviando para assinatura';
});
const first = computed(() => {
  const list = review.value?.signers || [];
  if (list.length > 1 && options.order === 'simultaneous')
    return 'O cliente e o motorista já têm o link no WhatsApp.';
  const signer =
    options.order === 'driver_first' ? list[list.length - 1] : list[0];
  return signer ? `${signer.name} já tem o link no WhatsApp.` : '';
});
const stateOf = index => {
  if (index < stepDone.value) return 'done';
  if (index > stepDone.value) return 'next';
  return failed.value ? 'failed' : 'now';
};
const ICON = {
  done: 'i-lucide-check',
  now: 'i-lucide-loader-circle motion-safe:animate-spin',
  failed: 'i-lucide-x',
};
</script>

<template>
  <div class="doc-track" aria-live="polite">
    <header :class="{ 'is-done': done, 'is-failed': failed }">
      <span aria-hidden="true">
        <span
          class="size-7"
          :class="
            done ? 'i-lucide-check' : failed ? 'i-lucide-x' : 'i-lucide-send'
          "
        />
      </span>
      <h3>{{ title }}</h3>
      <p v-if="done">
        {{ first }} A trilha da conversa mostra quando a assinatura cair.
      </p>
      <p v-else-if="failed">{{ progress.error }}</p>
      <p v-else-if="slow">
        A ClickSign está demorando. O envio continua sozinho: pode fechar e
        acompanhar pela trilha da conversa.
      </p>
      <p v-else-if="retrying">
        A ClickSign não respondeu na primeira vez. Tentando de novo, sem mandar
        em dobro.
      </p>
      <p v-else>Leva uns 10 segundos. Pode fechar: o envio continua.</p>
    </header>
    <ol>
      <li
        v-for="(item, index) in SEND_STEPS"
        :key="item.key"
        :class="`is-${stateOf(index)}`"
        :aria-current="stateOf(index) === 'now' ? 'step' : undefined"
      >
        <span aria-hidden="true">
          <span class="size-3.5" :class="ICON[stateOf(index)]" />
        </span>
        {{ item.label }}
      </li>
    </ol>
  </div>
</template>

<style scoped>
.doc-track {
  max-width: 26rem;
  padding: 1rem 0;
  margin: 0 auto;
}

.doc-track header {
  text-align: center;
}

.doc-track header > span {
  display: inline-grid;
  width: 4rem;
  height: 4rem;
  place-items: center;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border-radius: 999px;
}

.doc-track header.is-done > span {
  color: #fff;
  background: var(--f-sage-fill);
}

.doc-track header.is-failed > span {
  color: var(--f-brick);
  background: var(--f-brick-soft);
}

.doc-track h3 {
  margin: 0.875rem 0 0.25rem;
  font-size: 1.125rem;
  font-weight: 650;
  letter-spacing: -0.01em;
}

.doc-track p {
  margin: 0;
  font-size: 0.875rem;
  line-height: 1.5;
  color: var(--f-ink-2);
  text-wrap: pretty;
}

.doc-track ol {
  padding: 0;
  margin: 1.5rem 0 0;
  list-style: none;
}

.doc-track li {
  position: relative;
  display: flex;
  gap: 0.75rem;
  align-items: center;
  min-height: 2.5rem;
  font-size: 0.875rem;
  color: var(--f-ink-2);
}

.doc-track li + li::before {
  position: absolute;
  top: -0.5rem;
  left: 0.75rem;
  width: 1px;
  height: 1rem;
  content: '';
  background: var(--f-line);
}

.doc-track li > span {
  display: grid;
  flex: 0 0 auto;
  width: 1.5rem;
  height: 1.5rem;
  place-items: center;
  background: var(--f-field);
  border-radius: 999px;
}

.doc-track .is-done > span {
  color: var(--f-sage);
  background: var(--f-sage-soft);
}

.doc-track .is-now {
  font-weight: 600;
  color: var(--f-ink);
}

.doc-track .is-now > span {
  color: var(--f-accent);
  background: var(--f-accent-soft);
}

.doc-track .is-failed {
  color: var(--f-brick);
}

.doc-track .is-failed > span {
  background: var(--f-brick-soft);
}
</style>
