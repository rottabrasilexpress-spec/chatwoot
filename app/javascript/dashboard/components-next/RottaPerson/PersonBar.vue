<script setup>
import { computed, onBeforeUnmount, ref, watch } from 'vue';
import { useStore } from 'vuex';
import { onClickOutside } from '@vueuse/core';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { useAlert } from 'dashboard/composables';
import { showLabelToast } from 'dashboard/helper/rottaLabelToast';
import { messageOnScreen } from 'dashboard/helper/rottaMessageJump';
import { canonicalLabel } from 'dashboard/helper/rottaArchiveRecovery';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import RottaAutomaticLabelsAPI from 'dashboard/api/rottaAutomaticLabels';
import types from 'dashboard/store/mutation-types';
import {
  PERSON_KEY,
  firstNameOf,
  personNeeded,
  personPhase,
} from 'dashboard/helper/rottaPersonNeeded';
import './person.css';

// Above the message field: the client who waits for a person of the team, and
// the question when the server is not sure the last message settled it.
const props = defineProps({
  conversation: { type: Object, required: true },
  name: { type: String, default: '' },
});

const TICK_MS = 5000;
// How long a click made by mistake can be taken back.
const UNDO_MS = 8000;
const store = useStore();
const now = ref(Date.now());
const busy = ref(false);
const menuOpen = ref(false);
const menu = ref(null);
let clock = null;
// The conversation whose notice was closed here a moment ago.
const closed = ref(null);
let undoClock = null;

const person = computed(() => personNeeded(props.conversation));
const first = computed(() => firstNameOf(props.name));
const isClosed = computed(() => closed.value?.id === props.conversation.id);
const phase = computed(() =>
  person.value && !isClosed.value
    ? personPhase(person.value, props.conversation.messages, now.value)
    : ''
);
const title = computed(
  () => `${first.value || 'Este cliente'} precisa de uma pessoa`
);
const text = computed(() => {
  if (phase.value === 'checking')
    return 'Conferindo se a resposta da equipe resolve isso.';
  if (phase.value === 'asking')
    return `A última mensagem respondeu o que ${first.value || 'o cliente'} pediu?`;
  return person.value?.quote
    ? `“${person.value.quote}”`
    : 'O aviso fica até alguém da equipe responder.';
});

const stopClock = () => {
  clearInterval(clock);
  clock = null;
};
watch(
  phase,
  value => {
    stopClock();
    now.value = Date.now();
    if (value !== 'checking') return;
    clock = setInterval(() => {
      now.value = Date.now();
    }, TICK_MS);
  },
  { immediate: true }
);
// A message that arrives after a quiet hour must be measured against now.
watch(
  () => props.conversation.messages?.length,
  () => {
    now.value = Date.now();
  }
);
watch(
  () => props.conversation.id,
  () => {
    menuOpen.value = false;
  }
);
const forget = () => {
  clearTimeout(undoClock);
  closed.value = null;
};
onBeforeUnmount(() => {
  stopClock();
  clearTimeout(undoClock);
});
onClickOutside(menu, () => {
  menuOpen.value = false;
});

const keep = (id, info) => {
  const chat = store.getters.getConversationById(id) || props.conversation;
  store.commit(types.UPDATE_CONVERSATION, {
    id,
    updated_at: chat.updated_at,
    additional_attributes: {
      ...chat.additional_attributes,
      [PERSON_KEY]: info,
    },
  });
};

const decide = async (decision, messageId) => {
  if (busy.value) return false;
  const { id } = props.conversation;
  busy.value = true;
  menuOpen.value = false;
  try {
    const { data } = await RottaAutomaticLabelsAPI.personNeeded({
      conversation_id: id,
      decision,
      message_id: messageId,
    });
    keep(id, data.info);
    return true;
  } catch (error) {
    useAlert(
      error?.response?.data?.error ||
        'Não consegui salvar. O aviso continua, tente de novo.'
    );
    return false;
  } finally {
    busy.value = false;
  }
};

// One click: the notice leaves the screen at once and the server saves it
// behind. It only comes back if saving failed, or by "Desfazer".
const resolve = async () => {
  if (busy.value) return;
  const { id } = props.conversation;
  forget();
  closed.value = { id };
  const saved = await decide('resolved');
  if (closed.value?.id !== id) return;
  if (saved) undoClock = setTimeout(forget, UNDO_MS);
  else forget();
};

const undo = async () => {
  clearTimeout(undoClock);
  await decide('reopen');
  forget();
};

const removeLabel = async () => {
  if (busy.value) return;
  busy.value = true;
  menuOpen.value = false;
  const { id, labels } = props.conversation;
  const isCaio = label => canonicalLabel(label) === 'caio-atencao';
  try {
    const result = await store.dispatch('conversationLabels/update', {
      conversationId: id,
      labels: labels.filter(label => !isCaio(label)),
    });
    if (result === true || result?.status === 'success')
      showLabelToast({
        action: 'removed',
        title: 'Caio Atenção',
        color: '#c98b22',
      });
    else useAlert('Não consegui tirar a etiqueta. Tente de novo.');
  } catch {
    useAlert('Não consegui tirar a etiqueta. Tente de novo.');
  } finally {
    busy.value = false;
  }
};

const showMessage = async () => {
  const { messageId } = person.value;
  if (await messageOnScreen(messageId))
    emitter.emit(BUS_EVENTS.SCROLL_TO_MESSAGE, { messageId });
  else
    useAlert(
      'A conversa ainda está carregando as mensagens antigas. Clique de novo daqui a pouco.'
    );
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <section
    v-if="isClosed"
    class="rotta-person person-bar is-closed"
    data-phase="closed"
  >
    <Icon
      icon="i-lucide-circle-check"
      class="person-bar__bell"
      aria-hidden="true"
    />
    <p class="person-bar__text" role="status">
      <b class="person-bar__title">Aviso encerrado</b>
      <span class="person-bar__sub">
        A etiqueta Caio Atenção continua no cliente.
      </span>
    </p>
    <div class="person-bar__actions">
      <button type="button" class="person-btn" :disabled="busy" @click="undo">
        Desfazer
      </button>
    </div>
  </section>
  <section
    v-else-if="person"
    class="rotta-person person-bar"
    :aria-label="title"
    :data-phase="phase"
  >
    <Icon icon="i-lucide-bell" class="person-bar__bell" aria-hidden="true" />
    <p class="person-bar__text" aria-live="polite">
      <b class="person-bar__title">{{ title }}</b>
      <span
        v-if="person.why && phase === 'waiting'"
        class="person-bar__why"
        :title="person.why"
      >
        {{ person.why }}
      </span>
      <span class="person-bar__sub" :title="person.quote || text">
        {{ text }}
      </span>
    </p>
    <div v-if="phase === 'asking'" class="person-bar__actions">
      <button
        type="button"
        class="person-btn is-main"
        :disabled="busy"
        @click="resolve"
      >
        <Icon icon="i-lucide-check" class="size-4" aria-hidden="true" />
        Sim, resolvido
      </button>
      <button
        type="button"
        class="person-btn"
        :disabled="busy"
        @click="decide('not_yet', person.asked)"
      >
        Ainda não
      </button>
    </div>
    <div v-else class="person-bar__actions">
      <button
        v-if="phase === 'waiting' && person.messageId"
        type="button"
        class="person-btn"
        @click="showMessage"
      >
        Ver a mensagem
      </button>
      <button
        type="button"
        class="person-btn is-main"
        :disabled="busy"
        @click="resolve"
      >
        <Icon icon="i-lucide-check" class="size-4" aria-hidden="true" />
        Já resolvi
      </button>
      <div ref="menu" class="person-bar__menu">
        <button
          type="button"
          class="person-btn is-more"
          aria-label="Mais opções do aviso"
          title="Mais opções"
          aria-haspopup="menu"
          :aria-expanded="menuOpen"
          :disabled="busy"
          @click="menuOpen = !menuOpen"
          @keydown.esc="menuOpen = false"
        >
          <Icon icon="i-lucide-ellipsis" class="size-4" aria-hidden="true" />
        </button>
        <Transition name="person-menu">
          <div
            v-if="menuOpen"
            class="person-menu"
            role="menu"
            @keydown.esc="menuOpen = false"
          >
            <button type="button" role="menuitem" @click="removeLabel">
              <Icon icon="i-lucide-tag" class="size-4" />
              <span>
                <b>Tirar o aviso e a etiqueta</b>
                <small>O cliente sai de Caio Atenção</small>
              </span>
            </button>
          </div>
        </Transition>
      </div>
    </div>
  </section>
</template>

<style scoped>
/* One line. The handle that resizes the message field covers 1rem above it with
   a veil: the bar stays over that veil and leaves room to grab the handle. */
.person-bar {
  position: relative;
  z-index: 11;
  display: flex;
  gap: 0.625rem;
  align-items: center;
  min-height: 2.5rem;
  padding: 0.25rem 0.375rem 0.25rem 0.875rem;
  margin: 0.5rem 0.75rem 0.75rem;
  container-type: inline-size;
  color: var(--p-text);
  background: var(--p-soft);
  border-radius: 0.875rem;
}

.person-bar__bell {
  flex-shrink: 0;
  width: 1.1875rem;
  height: 1.1875rem;
  color: var(--p-ink);
}

.person-bar__text {
  display: flex;
  flex: 1;
  gap: 0.5rem;
  align-items: baseline;
  min-width: 0;
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.25rem;
}

.person-bar__text > * {
  min-width: 0;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.person-bar__title {
  flex-shrink: 0;
  max-width: 100%;
  font-weight: 600;
  color: var(--p-ink);
}

.person-bar__why {
  flex-shrink: 0;
  max-width: 55%;
}

.person-bar__sub {
  flex: 1;
  color: rgb(var(--slate-11));
}

/* A narrow conversation keeps what matters: the reason while it waits, the
   question while it asks. The rest is on the title of the text. */
@container (max-width: 47rem) {
  .person-bar__why {
    flex-shrink: 1;
    max-width: none;
  }

  .person-bar__why + .person-bar__sub,
  [data-phase='asking'] .person-bar__title {
    display: none;
  }
}

.person-bar__actions {
  display: flex;
  flex-shrink: 0;
  gap: 0.375rem;
}

.person-btn {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  justify-content: center;
  min-height: 1.875rem;
  padding: 0.25rem 0.75rem;
  font-size: 0.8125rem;
  font-weight: 550;
  line-height: 1.2;
  color: var(--p-text);
  white-space: nowrap;
  border-radius: 999px;
  transition:
    transform 140ms cubic-bezier(0.23, 1, 0.32, 1),
    background-color 140ms ease;
}

.person-btn.is-main {
  background: var(--p-button);
}

.person-btn.is-more {
  width: 1.875rem;
  padding: 0;
}

.person-btn:active {
  transform: scale(0.97);
}

.person-btn:disabled {
  opacity: 0.6;
}

.person-btn:focus-visible,
.person-menu button:focus-visible {
  outline: 2px solid var(--p-ink);
  outline-offset: 1px;
}

@media (hover: hover) and (pointer: fine) {
  .person-btn:not(.is-main):hover,
  .person-menu button:hover {
    background: var(--p-press);
  }
}

.person-bar__menu {
  position: relative;
}

.person-menu {
  position: absolute;
  right: 0;
  bottom: calc(100% + 0.5rem);
  z-index: 30;
  width: 17.5rem;
  max-width: calc(100vw - 2rem);
  padding: 0.375rem;
  background: var(--rotta-card, #fffdf9);
  border-radius: 0.875rem;
  box-shadow:
    0 0 0 0.5px rgb(60 45 30 / 0.16),
    0 12px 32px -8px rgb(40 28 14 / 0.32);
  transform-origin: bottom right;
}

.dark .person-menu {
  background: var(--rotta-card, #2e2a25);
  box-shadow:
    0 0 0 0.5px rgb(255 245 230 / 0.16),
    0 12px 32px -8px rgb(0 0 0 / 0.6);
}

.person-menu p {
  padding: 0.375rem 0.625rem;
  margin: 0;
  font-size: 0.75rem;
  color: rgb(var(--slate-11));
}

.person-menu button {
  display: flex;
  gap: 0.625rem;
  align-items: flex-start;
  width: 100%;
  min-height: 2.75rem;
  padding: 0.5rem 0.625rem;
  font-size: 0.8125rem;
  line-height: 1.125rem;
  color: var(--p-text);
  text-align: start;
  border-radius: 0.625rem;
}

.person-menu b,
.person-menu small {
  display: block;
}

.person-menu b {
  font-weight: 550;
}

.person-menu small {
  font-size: 0.75rem;
  color: rgb(var(--slate-11));
}

.person-menu-enter-active {
  transition:
    opacity 160ms ease,
    transform 160ms cubic-bezier(0.23, 1, 0.32, 1);
}

.person-menu-leave-active {
  transition: opacity 100ms ease;
}

.person-menu-enter-from {
  opacity: 0;
  transform: scale(0.96);
}

.person-menu-leave-to {
  opacity: 0;
}

@media (max-width: 767px) {
  .person-bar {
    flex-wrap: wrap;
    gap: 0.375rem 0.5rem;
    padding: 0.5rem 0.625rem 0.5rem 0.75rem;
    margin: 0.375rem 0.5rem 0.75rem;
    border-radius: 1.125rem;
  }

  .person-bar__text {
    font-size: 0.875rem;
  }

  .person-bar__actions {
    flex: 1 0 100%;
    gap: 0.5rem;
  }

  .person-btn {
    min-height: 2.75rem;
    font-size: 0.9375rem;
  }

  .person-btn.is-main {
    flex: 1;
  }

  .person-btn.is-more {
    width: 2.75rem;
  }

  .is-closed .person-bar__actions {
    flex: 0 0 auto;
  }
}

@media (prefers-reduced-motion: reduce) {
  .person-btn,
  .person-menu-enter-active {
    transition: opacity 120ms ease;
  }

  .person-menu-enter-from {
    transform: none;
  }
}
</style>

<style>
/* A minimized window waits above the bar, not over its buttons. */
body:has(.person-bar) .rw-pill {
  margin-bottom: 3.25rem;
}
</style>
