<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
// Where the document is: check, see the PDF, send, follow. A step already
// done can be opened again until the document is sent.
defineProps({
  position: { type: Number, required: true },
  locked: { type: Boolean, default: false },
});
const emit = defineEmits(['back']);
const NAMES = ['Conferir', 'Ver o PDF', 'Enviar', 'Acompanhar'];
</script>

<template>
  <ol class="doc-steps" aria-label="Etapas">
    <li
      v-for="(name, index) in NAMES"
      :key="name"
      :class="{ 'is-done': index < position, 'is-now': index === position }"
      :aria-current="index === position ? 'step' : undefined"
    >
      <button
        type="button"
        :disabled="index >= position || position === 3 || locked"
        @click="emit('back', index)"
      >
        <span aria-hidden="true">
          <span
            v-if="index < position"
            class="i-lucide-check size-3.5"
          /><template v-else>{{ index + 1 }}</template>
        </span>
        {{ name }}
      </button>
    </li>
  </ol>
</template>

<style scoped>
.doc-steps {
  display: flex;
  flex: 0 0 auto;
  gap: 0.25rem;
  padding: 0.625rem 1rem;
  margin: 0;
  list-style: none;
  border-bottom: 1px solid var(--f-line);
}

.doc-steps li {
  flex: 1 1 0;
  min-width: 0;
}

.doc-steps button {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  width: 100%;
  min-height: 2rem;
  padding: 0;
  font-size: 0.8125rem;
  font-weight: 500;
  color: var(--f-ink-3);
  white-space: nowrap;
  background: none;
  border: 0;
  opacity: 1;
}

.doc-steps button::after {
  flex: 1 1 auto;
  height: 1px;
  margin-right: 0.5rem;
  content: '';
  background: var(--f-line);
}

.doc-steps li:last-child {
  flex: 0 0 auto;
}

.doc-steps li:last-child button::after {
  display: none;
}

.doc-steps button > span {
  display: grid;
  flex: 0 0 auto;
  width: 1.5rem;
  height: 1.5rem;
  font-size: 0.75rem;
  font-weight: 650;
  place-items: center;
  background: var(--f-field);
  border-radius: 999px;
}

.doc-steps .is-now button {
  font-weight: 650;
  color: var(--f-ink);
}

.doc-steps .is-now button > span {
  color: #fff;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #ba6b42),
    var(--rotta-accent-bottom, #a45730)
  );
}

.doc-steps .is-done button {
  color: var(--f-ink-2);
}

.doc-steps .is-done button > span {
  color: var(--f-sage);
  background: var(--f-sage-soft);
}

@media (max-width: 720px) {
  .doc-steps button {
    flex-direction: column;
    gap: 0.25rem;
    font-size: 0.6875rem;
  }

  .doc-steps button::after {
    display: none;
  }

  .doc-steps li:last-child {
    flex: 1 1 0;
  }
}
</style>
