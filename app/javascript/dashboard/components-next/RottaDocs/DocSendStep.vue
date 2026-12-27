<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import { formatWhatsapp } from '../RottaHub/inventoryDocs';
import { deadlineDay } from './docFields';

// Step 3: who gets it, on which number, and until when.
const props = defineProps({
  maker: { type: Object, required: true },
});
const emit = defineEmits(['fix']);

const { options, review } = props.maker;
const DAYS = [2, 3, 5, 7, 15];
const ORDERS = [
  { value: 'customer_first', label: 'Cliente primeiro' },
  { value: 'driver_first', label: 'Motorista primeiro' },
  { value: 'simultaneous', label: 'Os dois juntos' },
];
const ROLE = { customer: 'Cliente', driver: 'Motorista' };
const signers = computed(() => {
  const list = [...(review.value?.signers || [])];
  return options.order === 'driver_first' ? list.reverse() : list;
});
const inTurn = computed(
  () => signers.value.length > 1 && options.order !== 'simultaneous'
);
const turnText = index => {
  if (!inTurn.value) return 'Recebe o link agora';
  return index === 0
    ? 'Recebe o link agora'
    : 'Recebe depois que o primeiro assinar';
};
</script>

<template>
  <div class="doc-send">
    <section>
      <h3>Quem assina</h3>
      <ol class="doc-send__people">
        <li v-for="(signer, index) in signers" :key="signer.role">
          <span
            class="doc-send__badge"
            :class="`is-${signer.role}`"
            aria-hidden="true"
          >
            <span
              class="size-4"
              :class="
                signer.role === 'driver' ? 'i-lucide-truck' : 'i-lucide-user'
              "
            />
          </span>
          <span class="doc-send__who">
            <small>{{ ROLE[signer.role] }}</small>
            <strong>{{ signer.name }}</strong>
            <span>
              <span class="i-ri-whatsapp-fill size-3.5" aria-hidden="true" />
              {{ formatWhatsapp(signer.phone) }}
            </span>
            <small>{{ turnText(index) }}</small>
          </span>
          <button
            type="button"
            class="fin-btn is-soft"
            @click="emit('fix', signer.role)"
          >
            Corrigir
          </button>
        </li>
      </ol>
      <div
        v-if="signers.length > 1"
        class="fin-segments"
        role="group"
        aria-label="Ordem das assinaturas"
      >
        <button
          v-for="order in ORDERS"
          :key="order.value"
          type="button"
          :class="{ 'is-on': options.order === order.value }"
          :aria-pressed="options.order === order.value"
          @click="options.order = order.value"
        >
          {{ order.label }}
        </button>
      </div>
    </section>

    <section>
      <h3>Prazo para assinar</h3>
      <div class="fin-segments" role="group" aria-label="Prazo em dias">
        <button
          v-for="days in DAYS"
          :key="days"
          type="button"
          :class="{ 'is-on': options.days === days }"
          :aria-pressed="options.days === days"
          @click="options.days = days"
        >
          {{ days }} dias
        </button>
      </div>
      <p>Vale até o fim de {{ deadlineDay(options.days) }}.</p>
    </section>

    <section>
      <h3>
        <label for="doc-send-copy">Cópia por e-mail quando assinar</label>
      </h3>
      <input
        id="doc-send-copy"
        v-model="options.emails"
        class="fin-input"
        type="text"
        inputmode="email"
        autocomplete="off"
        placeholder="Sem cópia"
      />
      <p>Até 4 e-mails, separados por vírgula.</p>
    </section>
  </div>
</template>

<style scoped>
.doc-send {
  display: grid;
  gap: 1.5rem;
  max-width: 38rem;
  margin: 0 auto;
}

.doc-send h3 {
  margin: 0 0 0.5rem;
  font-size: 0.875rem;
  font-weight: 650;
}

.doc-send h3 label {
  margin: 0;
  font: inherit;
  color: inherit;
}

.doc-send p {
  margin: 0.5rem 0 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.doc-send__people {
  padding: 0;
  margin: 0;
  overflow: hidden;
  list-style: none;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.doc-send__people + .fin-segments {
  margin-top: 0.75rem;
}

.doc-send__people li {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  padding: 0.75rem 0.875rem;
}

.doc-send__people li + li {
  box-shadow: inset 0 1px 0 var(--f-line);
}

.doc-send__badge {
  display: grid;
  flex: 0 0 auto;
  width: 2.25rem;
  height: 2.25rem;
  place-items: center;
  color: var(--f-sage);
  background: var(--f-sage-soft);
  border-radius: 999px;
}

.doc-send__badge.is-driver {
  color: var(--f-accent);
  background: var(--f-accent-soft);
}

.doc-send__who {
  display: grid;
  flex: 1 1 auto;
  min-width: 0;
  font-size: 0.8125rem;
}

.doc-send__who strong {
  font-size: 0.875rem;
  font-weight: 600;
  overflow-wrap: anywhere;
}

.doc-send__who > span {
  display: flex;
  gap: 0.25rem;
  align-items: center;
}

.doc-send__who > span > span {
  color: #25a35a;
}

.doc-send__who small {
  font-size: 0.75rem;
  color: var(--f-ink-2);
}
</style>
