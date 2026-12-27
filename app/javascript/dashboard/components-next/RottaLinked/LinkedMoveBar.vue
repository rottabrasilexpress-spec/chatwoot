<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import { useRouter } from 'vue-router';
import { useAccount } from 'dashboard/composables/useAccount';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { barText, isDoubt } from 'dashboard/helper/rottaLinkedMoves';
import { useLinkedMoves } from './useLinkedMoves';

// One quiet line above the message field: somebody else talks about this move.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
});

const router = useRouter();
const { accountId } = useAccount();
const { links } = useLinkedMoves(() => props.contact, { brief: true });
const link = computed(() => links.value[0]);
const others = computed(() => links.value.length - 1);
const text = computed(() => link.value && barText(link.value));
const open = () =>
  router.push(
    frontendURL(
      `accounts/${accountId.value}/conversations/${link.value.conversation_id}`
    )
  );
</script>

<template>
  <section
    v-if="link"
    class="rotta-fin linked-bar"
    :class="{ 'is-doubt': isDoubt(link) }"
    aria-label="Mesma mudança"
  >
    <span class="i-lucide-users-round linked-bar__icon" aria-hidden="true" />
    <p :title="text">
      {{ text }}
      <span v-if="others > 0">e mais {{ others }}</span>
    </p>
    <button
      v-if="link.conversation_id"
      type="button"
      class="fin-btn is-plain"
      :aria-label="`Abrir a conversa de ${link.name}`"
      @click="open"
    >
      Abrir<span class="linked-bar__more">&nbsp;conversa</span>
    </button>
  </section>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style scoped>
/* Over the veil of the handle that resizes the message field, as PersonBar. */
.linked-bar {
  position: relative;
  z-index: 11;
  display: flex;
  gap: 0.5rem;
  align-items: center;
  min-height: 2.25rem;
  padding: 0.125rem 0.375rem 0.125rem 0.875rem;
  margin: 0.5rem 0.75rem 0.75rem;
  background: var(--f-field);
  border-radius: 0.875rem;
}

.linked-bar:has(+ .person-bar) {
  margin-bottom: 0;
}

.linked-bar__icon {
  flex-shrink: 0;
  width: 1rem;
  height: 1rem;
  color: var(--f-ink-2);
}

.is-doubt .linked-bar__icon {
  color: var(--f-amber);
}

.linked-bar p {
  flex: 1;
  min-width: 0;
  margin: 0;
  overflow: hidden;
  font-size: 0.8125rem;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.linked-bar p span {
  color: var(--f-ink-2);
}

.linked-bar .fin-btn {
  flex-shrink: 0;
  min-height: 1.75rem;
  color: var(--f-accent);
}

@media (max-width: 767px) {
  .linked-bar__more {
    display: none;
  }

  .linked-bar {
    margin: 0.375rem 0.5rem 0.75rem;
  }

  .linked-bar .fin-btn {
    min-height: 2.75rem;
  }
}
</style>
