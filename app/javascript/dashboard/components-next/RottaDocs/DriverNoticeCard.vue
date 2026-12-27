<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, ref } from 'vue';
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { whatsappParts } from 'dashboard/helper/driverGroup';
import { driverNotice } from 'dashboard/helper/hubClientNotice';

// The driver is not in this conversation: the text is copied, or WhatsApp opens
// on his number with it written. Sending is the agent's click there.
const props = defineProps({
  driver: { type: Object, required: true },
  doc: { type: Object, required: true },
  docKey: { type: String, required: true },
  move: { type: Object, default: null },
});
const text = computed(() =>
  driverNotice(props.docKey, {
    name: props.driver.name,
    doc: props.doc,
    move: props.move,
  })
);
const parts = computed(() => whatsappParts(text.value));
const link = computed(() => {
  const digits = String(props.driver.phone || '').replace(/\D/g, '');
  const phone = digits.length > 11 ? digits : `55${digits}`;
  return `https://wa.me/${phone}?text=${encodeURIComponent(text.value)}`;
});
const copied = ref(false);
let timer = null;
const copy = async () => {
  try {
    await copyTextToClipboard(text.value);
    copied.value = true;
    clearTimeout(timer);
    timer = setTimeout(() => {
      copied.value = false;
    }, 1800);
  } catch (error) {
    useAlert('Não foi possível copiar o texto.');
  }
};
onBeforeUnmount(() => clearTimeout(timer));
</script>

<template>
  <section class="driver-notice" aria-label="Avisar o motorista">
    <header>
      <span class="i-lucide-truck size-5" aria-hidden="true" />
      <div>
        <h3>Avisar o motorista</h3>
        <p>{{ driver.name }}</p>
      </div>
    </header>
    <p class="driver-notice__text">
      <template v-for="(part, index) in parts" :key="index">
        <strong v-if="part.bold">{{ part.text }}</strong>
        <template v-else>{{ part.text }}</template>
      </template>
    </p>
    <div>
      <button type="button" class="fin-btn is-soft" @click="copy">
        <span
          class="size-4"
          :class="copied ? 'i-lucide-check' : 'i-lucide-copy'"
          aria-hidden="true"
        />
        <span aria-live="polite">{{ copied ? 'Copiado' : 'Copiar' }}</span>
      </button>
      <a
        class="fin-btn is-soft"
        :href="link"
        target="_blank"
        rel="noopener noreferrer"
      >
        <span class="i-ri-whatsapp-fill size-4" aria-hidden="true" />
        Abrir no WhatsApp
      </a>
    </div>
  </section>
</template>

<style scoped>
.driver-notice {
  padding: 0.875rem 1rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.driver-notice header {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  color: var(--f-accent);
}

.driver-notice h3 {
  margin: 0;
  font-size: 0.9375rem;
  font-weight: 650;
  color: var(--f-ink);
}

.driver-notice header p {
  margin: 0;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.driver-notice__text {
  padding: 0.75rem;
  margin: 0.75rem 0;
  font-size: 0.8125rem;
  line-height: 1.45;
  white-space: pre-wrap;
  background: var(--f-field);
  border-radius: 0.75rem;
}

.driver-notice > div {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}

.driver-notice > div .fin-btn {
  flex: 1 1 auto;
  min-height: 2.375rem;
  text-decoration: none;
}
</style>
