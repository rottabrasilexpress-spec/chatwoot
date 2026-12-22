<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, ref } from 'vue';
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { whatsappPieces } from 'dashboard/helper/rottaAi';

// A finished piece the AI delivered: a message for the client (looks like the
// WhatsApp bubble) or something for the team.
const props = defineProps({
  text: { type: Object, required: true },
});
const emit = defineEmits(['use']);

const LONG = 900;
const isForClient = computed(() => props.text.audience === 'cliente');
const isLong = computed(() => props.text.body.length > LONG);
const expanded = ref(false);
const pieces = computed(() => whatsappPieces(props.text.body));
const copied = ref(false);

const copy = async () => {
  await copyTextToClipboard(props.text.body);
  copied.value = true;
  useAlert('Texto copiado.');
  window.setTimeout(() => {
    copied.value = false;
  }, 1600);
};
</script>

<template>
  <article class="ai-text" :class="{ 'is-client': isForClient }">
    <header class="ai-text__head">
      <span class="ai-text__title">{{ text.title }}</span>
      <span class="ai-text__who">
        {{ isForClient ? 'Para o cliente' : 'Só para a equipe' }}
      </span>
    </header>
    <div
      class="ai-text__body"
      :class="{ 'is-cut': isLong && !expanded }"
      :tabindex="isLong && !expanded ? -1 : undefined"
    >
      <template v-for="(piece, index) in pieces" :key="index">
        <strong v-if="piece.bold">{{ piece.text }}</strong>
        <em v-else-if="piece.italic">{{ piece.text }}</em>
        <template v-else>{{ piece.text }}</template>
      </template>
    </div>
    <button
      v-if="isLong"
      type="button"
      class="ai-text__more"
      :aria-expanded="expanded"
      @click="expanded = !expanded"
    >
      {{ expanded ? 'Mostrar menos' : 'Ver inteiro' }}
    </button>
    <p v-if="text.warning" class="ai-warn" role="status">
      <span class="i-lucide-triangle-alert size-4" aria-hidden="true" />
      <span>{{ text.warning }}</span>
    </p>
    <footer class="ai-text__foot">
      <button type="button" class="fin-btn" @click="copy">
        <span
          :class="copied ? 'i-lucide-check' : 'i-lucide-copy'"
          class="size-3.5"
          aria-hidden="true"
        />
        {{ copied ? 'Copiado' : 'Copiar' }}
      </button>
      <button
        v-if="isForClient"
        type="button"
        class="fin-btn is-main"
        @click="emit('use', text)"
      >
        <span class="i-lucide-corner-down-left size-3.5" aria-hidden="true" />
        {{ text.used_at ? 'Pôr de novo no campo' : 'Pôr no campo de mensagem' }}
      </button>
    </footer>
  </article>
</template>

<style scoped>
.ai-text {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  padding: 0.75rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.ai-text__head {
  display: flex;
  gap: 0.5rem;
  align-items: baseline;
  justify-content: space-between;
}

.ai-text__title {
  min-width: 0;
  font-size: 0.8125rem;
  font-weight: 650;
  letter-spacing: -0.01em;
}

.ai-text__who {
  flex: 0 0 auto;
  font-size: 0.6875rem;
  color: var(--f-ink-3);
}

.ai-text__body {
  padding: 0.625rem 0.75rem;
  font-size: 0.8125rem;
  line-height: 1.45;
  overflow-wrap: anywhere;
  white-space: pre-wrap;
  background: var(--f-field);
  border-radius: 0.75rem;
  user-select: text;
}

/* The same bubble the client will get. */
.is-client .ai-text__body {
  color: #16241a;
  background: #dbe6cf;
  border-radius: 0.875rem 0.875rem 0.25rem;
}

:global(.dark) .is-client .ai-text__body {
  color: #edf3e8;
  background: #35493a;
}

.ai-text__body.is-cut {
  max-height: 15rem;
  overflow: hidden;
  mask-image: linear-gradient(#000 75%, transparent);
}

.ai-text__more {
  align-self: center;
  padding: 0.125rem 0.75rem;
  margin-top: -0.375rem;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-accent);
  background: transparent;
  border: 0;
  border-radius: 999px;
}

.ai-text__foot {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  justify-content: flex-end;
}
</style>
