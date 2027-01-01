<script setup>
import {
  computed,
  nextTick,
  onBeforeUnmount,
  onMounted,
  ref,
  watch,
} from 'vue';
import AnnouncementCard from './AnnouncementCard.vue';
import {
  confirmReading,
  inbox,
  nextAnnouncement,
  readLater,
} from 'dashboard/helper/rottaAnnouncements';

// A poster in the middle of the screen: who has to read it confirms, or leaves
// it for later. One at a time, the oldest first.
const box = ref(null);
const saving = ref(false);
const failure = ref('');
const item = computed(() => nextAnnouncement.value);
const waiting = computed(
  () => inbox.list.filter(({ id }) => !inbox.later.includes(id)).length
);
const note = computed(() =>
  waiting.value > 1
    ? `Comunicado interno, mais ${waiting.value - 1} depois deste`
    : 'Comunicado interno'
);

const later = () => readLater(item.value.id);
const confirm = async () => {
  if (saving.value) return;
  saving.value = true;
  failure.value = '';
  try {
    await confirmReading(item.value.id);
  } catch {
    failure.value = 'Não deu para confirmar. Confira a internet.';
  } finally {
    saving.value = false;
  }
};

const before = document.activeElement;
const focus = async () => {
  await nextTick();
  box.value?.focus({ preventScroll: true });
};
watch(() => item.value?.id, focus);
onMounted(focus);
onBeforeUnmount(() => before?.isConnected && before.focus?.());
// The keyboard stays inside the poster while it is open.
const onTab = event => {
  const all = [...box.value.querySelectorAll('button, [tabindex="0"]')];
  const step = event.shiftKey ? all.length - 1 : 1;
  all[(all.indexOf(document.activeElement) + step) % all.length]?.focus();
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <Teleport to="body">
    <div
      v-if="item"
      ref="box"
      class="rotta-fin anot"
      role="dialog"
      tabindex="-1"
      aria-modal="true"
      :aria-label="`Comunicado: ${item.title}`"
      @keydown.esc.stop="later"
      @keydown.tab.prevent="onTab"
    >
      <AnnouncementCard :key="item.id" :item="item" :note="note">
        <p v-if="failure" class="anot__error" role="alert">{{ failure }}</p>
        <div class="anot__actions">
          <button type="button" class="fin-btn" @click="later">
            Ler depois
          </button>
          <button
            type="button"
            class="fin-btn is-main"
            :disabled="saving"
            @click="confirm"
          >
            Confirmar leitura
          </button>
        </div>
      </AnnouncementCard>
    </div>
  </Teleport>
</template>

<style scoped>
.anot {
  position: fixed;
  inset: 0;
  z-index: 9995;
  display: grid;
  place-items: center;
  outline: none;
  padding: calc(1rem + env(safe-area-inset-top)) 1rem
    calc(1rem + env(safe-area-inset-bottom));
  background: rgb(30 22 14 / 0.42);
  backdrop-filter: blur(6px);
  animation: anot-in 200ms ease-out;
}

.anot > :deep(.ann) {
  width: min(34rem, 100%);
  max-height: 100%;
  box-shadow: 0 24px 64px rgb(20 14 8 / 0.34);
  animation: anot-up 280ms cubic-bezier(0.23, 1, 0.32, 1);
}

.anot__actions {
  display: flex;
  flex-shrink: 0;
  gap: 0.625rem;
  justify-content: flex-end;
  padding: 0.875rem 1.25rem;
  border-top: 1px solid var(--f-line);
}

.anot__error {
  padding: 0 1.25rem 0.625rem;
  margin: 0;
  color: var(--f-bad, #9a3f37);
}

@keyframes anot-in {
  from {
    opacity: 0;
  }
}

@keyframes anot-up {
  from {
    opacity: 0;
    transform: translateY(0.75rem) scale(0.98);
  }
}

@media (pointer: coarse) {
  .anot .fin-btn.fin-btn {
    flex: 1;
    min-height: 2.75rem;
  }
}

@media (prefers-reduced-motion: reduce) {
  .anot,
  .anot > :deep(.ann) {
    animation: none;
  }
}
</style>
