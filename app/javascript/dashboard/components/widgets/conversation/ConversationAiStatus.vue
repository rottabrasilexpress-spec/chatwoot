<script setup>
import { computed, onMounted, onUnmounted, watch } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';

const props = defineProps({
  conversationId: { type: [Number, String], required: true },
  density: {
    type: String,
    default: 'header',
    validator: value => ['header', 'card', 'profile'].includes(value),
  },
});

// New messages already refresh the status through the store plugin; the timer
// is only a fallback for changes made outside the conversation.
const FALLBACK_REFRESH_MS = 60000;

const store = useStore();
const { t } = useI18n();
const record = computed(() =>
  store.getters['conversationAiStatus/getStatus'](props.conversationId)
);
const state = computed(() => record.value?.state || 'unknown');
const busy = computed(() =>
  store.getters['conversationAiStatus/isBusy'](props.conversationId)
);
const canToggle = computed(
  () =>
    ['active', 'blocked'].includes(state.value) &&
    record.value?.toggleable === true &&
    !busy.value
);
const label = computed(() => {
  if (state.value === 'blocked') return t('CONVERSATION.AI_STATUS.OFF');
  if (state.value === 'active') return t('CONVERSATION.AI_STATUS.ON');
  return t('CONVERSATION.AI_STATUS.UNKNOWN_SHORT');
});
const description = computed(() => {
  if (busy.value) return t('CONVERSATION.AI_STATUS.SAVING');
  if (state.value === 'blocked') {
    return `${t('CONVERSATION.AI_STATUS.BLOCKED')}. ${t('CONVERSATION.AI_STATUS.TURN_ON')}`;
  }
  if (state.value === 'active') {
    return `${t('CONVERSATION.AI_STATUS.ACTIVE')}. ${t('CONVERSATION.AI_STATUS.TURN_OFF')}`;
  }
  return t('CONVERSATION.AI_STATUS.UNKNOWN');
});
const clientName = () => {
  const conversation = store.getters.getConversationById?.(
    Number(props.conversationId)
  );
  return (
    conversation?.meta?.sender?.name?.trim() ||
    t('CONVERSATION.AI_STATUS.THIS_CLIENT')
  );
};

// The switch lives inside clickable rows (the conversation list), so a click
// on it must never open or select the conversation.
const toggle = async () => {
  if (!canToggle.value) return;
  const desired = state.value === 'active' ? 'blocked' : 'active';
  const name = clientName();
  try {
    const result = await store.dispatch('conversationAiStatus/setState', {
      conversationId: props.conversationId,
      desired,
    });
    if (result?.ignored) return;
    useAlert(
      result.state === 'active'
        ? t('CONVERSATION.AI_STATUS.TURNED_ON', { name })
        : t('CONVERSATION.AI_STATUS.TURNED_OFF', { name })
    );
  } catch (error) {
    // The switch is already back where it was; say why it did not change.
    const reason =
      error?.response?.status === 409
        ? t('CONVERSATION.AI_STATUS.BUSY')
        : error?.response?.data?.error ||
          (error?.response ? '' : t('CONVERSATION.AI_STATUS.OFFLINE'));
    useAlert(
      [t('CONVERSATION.AI_STATUS.FAILED', { name }), reason]
        .filter(Boolean)
        .join(' ')
    );
    store.dispatch('conversationAiStatus/refresh', props.conversationId);
  }
};
// Text colour stays on the root so the state reads in any surface; the
// switch itself carries the macOS look (Control Center toggle).
const statusClass = computed(() => {
  if (state.value === 'blocked') return 'text-n-ruby-11';
  if (state.value === 'active') return 'text-n-teal-11';
  return 'text-n-slate-10';
});

const requestStatus = () => {
  if (document.hidden) return;
  store.dispatch('conversationAiStatus/ensure', props.conversationId);
};

let refreshInterval;
onMounted(() => {
  store.dispatch('conversationAiStatus/subscribe', props.conversationId);
  requestStatus();
  document.addEventListener('visibilitychange', requestStatus);
  refreshInterval = setInterval(requestStatus, FALLBACK_REFRESH_MS);
});
onUnmounted(() => {
  clearInterval(refreshInterval);
  document.removeEventListener('visibilitychange', requestStatus);
  store.dispatch('conversationAiStatus/unsubscribe', props.conversationId);
});
watch(
  () => props.conversationId,
  (id, previousId) => {
    store.dispatch('conversationAiStatus/unsubscribe', previousId);
    store.dispatch('conversationAiStatus/subscribe', id);
    requestStatus();
  }
);
</script>

<template>
  <button
    type="button"
    role="switch"
    :aria-checked="state === 'active' ? 'true' : 'false'"
    :aria-busy="busy ? 'true' : 'false'"
    :aria-disabled="canToggle ? 'false' : 'true'"
    :data-ai-status="state"
    :data-density="density"
    :data-busy="busy ? 'true' : undefined"
    :aria-label="description"
    :title="description"
    class="rotta-ai-switch"
    :class="statusClass"
    @click.stop.prevent="toggle"
    @mousedown.stop
    @contextmenu.stop
    @touchstart.stop.passive
    @keydown.enter.stop
    @keydown.space.stop
  >
    <span class="rotta-ai-switch__glyph" aria-hidden="true">
      <span class="i-lucide-bot size-full" />
      <span v-if="state === 'blocked'" class="rotta-ai-switch__slash" />
    </span>
    <span class="rotta-ai-switch__track" aria-hidden="true">
      <span class="rotta-ai-switch__knob" />
    </span>
    <span class="rotta-ai-switch__label">{{ label }}</span>
  </button>
</template>

<style scoped>
/* A Control Center switch with the assistant's glyph: green and knob right
   when Isabela answers, grey and knob left when she is paused for this
   client. The word stays for screen readers and the header. */
.rotta-ai-switch {
  position: relative;
  display: inline-flex;
  margin: 0;
  font-family: inherit;
  cursor: pointer;
  border: 0;
  outline: none;
  -webkit-tap-highlight-color: transparent;
  touch-action: manipulation;
  user-select: none;
  transition:
    background-color 150ms ease,
    transform 160ms cubic-bezier(0.23, 1, 0.32, 1),
    opacity 150ms ease;
  flex-shrink: 0;
  align-items: center;
  gap: 0.3125rem;
  height: 1.375rem;
  padding: 0 0.4375rem 0 0.3125rem;
  font-size: 0.625rem;
  font-weight: 650;
  letter-spacing: 0.02em;
  line-height: 1;
  white-space: nowrap;
  background: rgb(var(--slate-12) / 0.045);
  border-radius: 999px;
  box-shadow: inset 0 0 0 0.5px rgb(var(--slate-12) / 0.12);
}

.rotta-ai-switch__glyph {
  position: relative;
  display: grid;
  width: 0.8125rem;
  height: 0.8125rem;
  place-items: center;
}

.rotta-ai-switch__slash {
  position: absolute;
  inset: -1px auto -1px 50%;
  width: 1.5px;
  background: currentColor;
  border-radius: 1px;
  box-shadow: 0 0 0 1px rgb(var(--solid-1));
  transform: rotate(-45deg);
}

.rotta-ai-switch__track {
  position: relative;
  display: block;
  width: 1.5rem;
  height: 0.875rem;
  background: rgb(var(--slate-9) / 0.45);
  border-radius: 999px;
  box-shadow: inset 0 1px 1.5px rgb(0 0 0 / 0.18);
  transition: background-color 200ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rotta-ai-switch__knob {
  position: absolute;
  top: 1px;
  left: 1px;
  width: 0.75rem;
  height: 0.75rem;
  background: linear-gradient(180deg, #fff, #f1f0ee);
  border-radius: 999px;
  box-shadow:
    0 1px 2px rgb(0 0 0 / 0.28),
    0 0 0 0.5px rgb(0 0 0 / 0.06);
  transition: transform 220ms cubic-bezier(0.23, 1, 0.32, 1);
}

[data-ai-status='active'] .rotta-ai-switch__track {
  background: linear-gradient(180deg, #4fae7c, #3c9468);
}

[data-ai-status='active'] .rotta-ai-switch__knob {
  transform: translateX(0.625rem);
}

[data-ai-status='blocked'] .rotta-ai-switch__track {
  background: rgb(var(--ruby-9) / 0.28);
}

[data-ai-status='unknown'] .rotta-ai-switch__knob {
  transform: translateX(0.3125rem);
  opacity: 0.7;
}

/* In the conversation list: just the glyph and the switch, no capsule. */
.rotta-ai-switch[data-density='card'] {
  gap: 0.25rem;
  height: 1rem;
  padding: 0;
  background: transparent;
  box-shadow: none;
}

.rotta-ai-switch[data-density='card'] .rotta-ai-switch__glyph {
  width: 0.6875rem;
  height: 0.6875rem;
}

.rotta-ai-switch[data-density='card'] .rotta-ai-switch__track {
  width: 1.25rem;
  height: 0.75rem;
}

.rotta-ai-switch[data-density='card'] .rotta-ai-switch__knob {
  width: 0.625rem;
  height: 0.625rem;
}

.rotta-ai-switch[data-density='card'][data-ai-status='active']
  .rotta-ai-switch__knob {
  transform: translateX(0.5rem);
}

.rotta-ai-switch[data-density='card'] .rotta-ai-switch__label {
  position: absolute;
  width: 1px;
  height: 1px;
  overflow: hidden;
  clip: rect(0 0 0 0);
  white-space: nowrap;
}

/* A bigger touch target than the drawn switch (44 px on phones). */
.rotta-ai-switch::after {
  position: absolute;
  inset: -0.5rem -0.375rem;
  content: '';
}

@media (hover: hover) and (pointer: fine) {
  .rotta-ai-switch:not([aria-disabled='true']):hover {
    background: rgb(var(--slate-12) / 0.08);
  }

  .rotta-ai-switch[data-density='card']:not([aria-disabled='true']):hover {
    background: transparent;
  }

  .rotta-ai-switch:not([aria-disabled='true']):hover .rotta-ai-switch__track {
    filter: brightness(1.06);
  }
}

.rotta-ai-switch:not([aria-disabled='true']):active {
  transform: scale(0.94);
}

.rotta-ai-switch:focus-visible {
  border-radius: 999px;
  box-shadow: 0 0 0 2px rgb(var(--brand) / 0.55);
}

.rotta-ai-switch[aria-disabled='true'] {
  cursor: default;
}

/* Waiting for n8n to confirm: the knob breathes and nothing else reacts. */
.rotta-ai-switch[data-busy='true'] {
  cursor: progress;
}

.rotta-ai-switch[data-busy='true'] .rotta-ai-switch__knob {
  animation: rotta-ai-switch-wait 900ms ease-in-out infinite;
}

@keyframes rotta-ai-switch-wait {
  50% {
    opacity: 0.45;
  }
}

@media (pointer: coarse) {
  .rotta-ai-switch[data-density='card']::after {
    inset: -0.75rem -0.5rem;
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-ai-switch[data-busy='true'] .rotta-ai-switch__knob {
    animation: none;
    opacity: 0.6;
  }

  .rotta-ai-switch__knob,
  .rotta-ai-switch__track {
    transition: none;
  }
}
</style>
