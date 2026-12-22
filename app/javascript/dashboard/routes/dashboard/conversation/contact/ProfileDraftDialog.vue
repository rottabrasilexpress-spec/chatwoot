<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onMounted, ref, watch } from 'vue';
import { useAlert } from 'dashboard/composables';
import { useStore } from 'dashboard/composables/store';
import {
  pendingProfileDraft,
  takeProfileDraft,
} from 'dashboard/composables/useProfileDrafts';
import {
  PROFILE_KEY,
  draftSummary,
  profileUpdate,
} from 'dashboard/helper/rottaProfileDraft';

// "Salvar as alterações de Maria?": shown when the profile was edited and the
// person went to another conversation or closed it without saving.
const store = useStore();
const dialog = ref(null);
const saveButton = ref(null);
const saving = ref(false);
const failed = ref(false);
const draft = pendingProfileDraft;
const rows = computed(() => draftSummary(draft.value?.changed));

const open = () => {
  failed.value = false;
  if (!dialog.value || dialog.value.open) return;
  dialog.value.showModal();
  saveButton.value?.focus();
};
onMounted(() => draft.value && open());
watch(draft, value => (value ? open() : dialog.value?.close()), {
  flush: 'post',
});

const discard = () => {
  if (saving.value || !draft.value) return;
  takeProfileDraft(draft.value.contactId);
};

const save = async () => {
  if (saving.value || !draft.value) return;
  const { contactId, changed, name } = draft.value;
  const contact = store.getters['contacts/getContact'](contactId);
  saving.value = true;
  failed.value = false;
  try {
    await store.dispatch('contacts/update', {
      id: contactId,
      customAttributes: profileUpdate(
        contact?.custom_attributes?.[PROFILE_KEY],
        changed
      ),
    });
    takeProfileDraft(contactId);
    useAlert(name ? `Perfil de ${name} salvo.` : 'Perfil da mudança salvo.');
  } catch (error) {
    failed.value = true;
  } finally {
    saving.value = false;
  }
};
</script>

<template>
  <Teleport to="body">
    <dialog
      ref="dialog"
      class="rotta-draft m-auto text-n-slate-12"
      aria-labelledby="rotta-draft-title"
      @cancel.prevent
    >
      <div v-if="draft" class="rotta-draft__body">
        <span class="rotta-draft__icon" aria-hidden="true">
          <span class="i-lucide-file-pen-line size-6" />
        </span>
        <h2 id="rotta-draft-title" class="rotta-draft__title">
          {{
            draft.name
              ? `Salvar as alterações de ${draft.name}?`
              : 'Salvar as alterações do perfil?'
          }}
        </h2>
        <p class="rotta-draft__text">
          Você mudou o perfil da mudança e saiu sem salvar.
        </p>
        <dl class="rotta-draft__list">
          <div v-for="row in rows" :key="row.key" class="rotta-draft__row">
            <dt>{{ row.label }}</dt>
            <dd :class="{ 'is-empty': !row.value }">
              {{ row.value || 'Apagado' }}
            </dd>
          </div>
        </dl>
        <p v-if="failed" class="rotta-draft__error" role="alert">
          Não foi possível salvar. Tente de novo.
        </p>
        <div class="rotta-draft__actions">
          <button
            type="button"
            class="rotta-draft__button"
            :disabled="saving"
            @click="discard"
          >
            Descartar
          </button>
          <button
            ref="saveButton"
            type="button"
            class="rotta-draft__button is-main"
            :disabled="saving"
            :aria-busy="saving"
            @click="save"
          >
            {{ saving ? 'Salvando…' : 'Salvar' }}
          </button>
        </div>
      </div>
    </dialog>
  </Teleport>
</template>

<style scoped>
/* macOS alert: glass, icon on top, grouped list and capsule buttons. */
.rotta-draft {
  width: calc(100% - 2rem);
  max-width: 25rem;
  padding: 0;
  background: var(--mac-glass-strong, rgb(var(--solid-1)));
  backdrop-filter: blur(30px) saturate(160%);
  -webkit-backdrop-filter: blur(30px) saturate(160%);
  border: 0;
  border-radius: 26px;
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.5),
    0 0 0 0.5px rgb(0 0 0 / 0.12),
    0 24px 60px rgb(0 0 0 / 0.22);
}

.rotta-draft[open] {
  animation: rotta-draft-in 220ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rotta-draft::backdrop {
  background: rgb(0 0 0 / 0.28);
}

.dark .rotta-draft {
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.1),
    0 0 0 0.5px rgb(255 255 255 / 0.14),
    0 24px 60px rgb(0 0 0 / 0.5);
}

.rotta-draft__body {
  display: flex;
  flex-direction: column;
  align-items: center;
  padding: 1.5rem 1.25rem 1.25rem;
  text-align: center;
}

.rotta-draft__icon {
  display: grid;
  place-items: center;
  width: 3.25rem;
  height: 3.25rem;
  color: #fff;
  background: rgb(var(--brand));
  border-radius: 14px;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.25);
}

.rotta-draft__title {
  margin: 0.75rem 0 0;
  font-size: 0.9375rem;
  font-weight: 600;
  line-height: 1.3;
  letter-spacing: -0.01em;
  overflow-wrap: anywhere;
}

.rotta-draft__text {
  margin: 0.25rem 0 0;
  font-size: 0.8125rem;
  line-height: 1.4;
  color: rgb(var(--slate-11));
}

.rotta-draft__list {
  width: 100%;
  max-height: 40vh;
  margin: 1rem 0 0;
  overflow-y: auto;
  text-align: start;
  background: rgb(var(--slate-12) / 0.05);
  border-radius: 14px;
}

.rotta-draft__row {
  padding: 0.6rem 0.75rem;
}

.rotta-draft__row + .rotta-draft__row {
  border-top: 1px solid rgb(var(--slate-12) / 0.08);
}

.rotta-draft__row dt {
  font-size: 0.75rem;
  color: rgb(var(--slate-11));
}

.rotta-draft__row dd {
  margin: 0.125rem 0 0;
  font-size: 0.8125rem;
  font-weight: 500;
  line-height: 1.4;
  overflow-wrap: anywhere;
}

.rotta-draft__row dd.is-empty {
  font-weight: 400;
  color: rgb(var(--slate-11));
}

.rotta-draft__error {
  margin: 0.75rem 0 0;
  font-size: 0.8125rem;
  color: rgb(var(--ruby-11));
}

.rotta-draft__actions {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.5rem;
  width: 100%;
  margin-top: 1.25rem;
}

.rotta-draft__button {
  height: 2.5rem;
  font-size: 0.8125rem;
  font-weight: 600;
  color: rgb(var(--slate-12));
  background: rgb(var(--slate-12) / 0.08);
  border: 0;
  border-radius: 999px;
  transition:
    background-color 150ms ease,
    transform 160ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rotta-draft__button.is-main {
  color: #fff;
  background: rgb(var(--brand));
}

.rotta-draft__button:active {
  transform: scale(0.97);
}

.rotta-draft__button:disabled {
  opacity: 0.6;
}

.rotta-draft__button:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

@media (pointer: coarse) {
  .rotta-draft__button {
    height: 2.75rem;
  }
}

@keyframes rotta-draft-in {
  from {
    opacity: 0;
    transform: scale(0.96);
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-draft[open] {
    animation: none;
  }
}
</style>
