<script setup>
import { computed, nextTick, reactive, ref } from 'vue';
import { vOnClickOutside } from '@vueuse/components';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { signingVideoFile } from 'dashboard/helper/signingVideo';
import {
  formatContactCard,
  formatEventCard,
  formatPixCard,
} from './rottaAttachFormatters';

const props = defineProps({
  disabled: { type: Boolean, default: false },
  multiple: { type: Boolean, default: true },
});

const emit = defineEmits(['upload']);

const COPY = {
  trigger: 'Anexar',
  back: 'Voltar',
  cancel: 'Cancelar',
  insert: 'Inserir na mensagem',
  savePix: 'Salvar como Pix padrão',
  changePix: 'Alterar Pix padrão',
  pixTitle: 'Pix da empresa',
  pixHint:
    'Cadastre uma vez a chave Pix da empresa. Ela fica salva como padrão para toda a equipe.',
  pixKey: 'Chave Pix',
  pixKeyPlaceholder: 'CNPJ, e-mail, telefone ou chave aleatória',
  pixHolder: 'Nome do recebedor',
  pixHolderPlaceholder: 'Rotta Brasil Express',
  pixSaved: 'Pix padrão salvo.',
  pixSaveError:
    'Não foi possível salvar o Pix. Só administradores podem alterar o Pix padrão.',
  contactTitle: 'Enviar contato',
  contactName: 'Nome',
  contactPhone: 'Telefone',
  contactPhonePlaceholder: '(11) 99999-9999',
  eventTitle: 'Criar evento',
  eventName: 'Título',
  eventNamePlaceholder: 'Ex.: Coleta da mudança',
  eventDate: 'Data',
  eventTime: 'Horário',
  eventPlace: 'Local',
  eventPlacePlaceholder: 'Endereço ou ponto de encontro',
};

const OPTIONS = [
  {
    key: 'document',
    label: 'Documento',
    icon: 'i-lucide-file-text',
    color: '#7f66ff',
    accept:
      '.pdf,.doc,.docx,.xls,.xlsx,.ppt,.pptx,.txt,.csv,.zip,.rar,application/pdf',
  },
  {
    key: 'media',
    label: 'Fotos e vídeos',
    icon: 'i-lucide-image',
    color: '#007bfc',
    accept: 'image/*,video/*',
  },
  {
    key: 'audio',
    label: 'Áudio',
    icon: 'i-lucide-headphones',
    color: '#ff6b2c',
    accept: 'audio/*',
  },
  {
    key: 'contact',
    label: 'Contato',
    icon: 'i-lucide-user-round',
    color: '#009de2',
  },
  { key: 'pix', label: 'Pix', icon: 'i-lucide-qr-code', color: '#32bcad' },
  {
    key: 'event',
    label: 'Evento',
    icon: 'i-lucide-calendar-days',
    color: '#ff2e74',
  },
  {
    key: 'signing',
    label: 'Vídeo: como assinar',
    icon: 'i-lucide-clapperboard',
    color: '#c8651b',
  },
];

const { currentAccount, updateAccount } = useAccount();

const isOpen = ref(false);
const view = ref('menu');
const isSaving = ref(false);
const fileInput = ref(null);
const currentAccept = ref('');
const panelRef = ref(null);

const pixForm = reactive({ key: '', holder: '' });
const contactForm = reactive({ name: '', phone: '' });
const eventForm = reactive({ name: '', date: '', time: '', place: '' });

const savedPix = computed(() => {
  const settings = currentAccount.value?.settings || {};
  const key = (settings.rotta_pix_key || '').trim();
  if (!key) return null;
  return { key, holder: (settings.rotta_pix_holder || '').trim() };
});

const isEditingPix = ref(false);
const showPixForm = computed(() => !savedPix.value || isEditingPix.value);

const focusFirstField = () =>
  nextTick(() => panelRef.value?.querySelector('input')?.focus());

const close = () => {
  isOpen.value = false;
  view.value = 'menu';
  isEditingPix.value = false;
};

const toggle = () => {
  if (props.disabled) return;
  if (isOpen.value) {
    close();
    return;
  }
  isOpen.value = true;
};

const insertText = text => {
  emitter.emit(BUS_EVENTS.INSERT_INTO_NORMAL_EDITOR, text);
  close();
};

const pickFile = accept => {
  currentAccept.value = accept;
  nextTick(() => fileInput.value?.click());
};

const onFilesPicked = event => {
  const files = Array.from(event.target.files || []);
  files.forEach(file => {
    emit('upload', {
      name: file.name,
      type: file.type,
      size: file.size,
      file,
    });
  });
  event.target.value = '';
  close();
};

// The ready video that teaches how to sign the contract.
const isLoadingVideo = ref(false);
const attachVideo = async () => {
  if (isLoadingVideo.value) return;
  isLoadingVideo.value = true;
  try {
    const file = await signingVideoFile();
    // Closed meanwhile: the person gave up, or is in another conversation.
    if (!isOpen.value) return;
    const { name, type, size } = file;
    emit('upload', { name, type, size, file });
    close();
  } catch (error) {
    useAlert('O vídeo não carregou. Tente de novo.');
  } finally {
    isLoadingVideo.value = false;
  }
};

const selectOption = option => {
  if (option.key === 'signing') {
    attachVideo();
    return;
  }
  if (option.accept) {
    pickFile(option.accept);
    return;
  }
  view.value = option.key;
  if (option.key === 'pix' && savedPix.value) {
    pixForm.key = savedPix.value.key;
    pixForm.holder = savedPix.value.holder;
  }
  focusFirstField();
};

const startEditingPix = () => {
  isEditingPix.value = true;
  focusFirstField();
};

const savePix = async () => {
  const key = pixForm.key.trim();
  if (!key || isSaving.value) return;
  isSaving.value = true;
  try {
    await updateAccount({
      rotta_pix_key: key,
      rotta_pix_holder: pixForm.holder.trim(),
    });
    isEditingPix.value = false;
    useAlert(COPY.pixSaved);
  } catch (error) {
    useAlert(COPY.pixSaveError);
  } finally {
    isSaving.value = false;
  }
};

const insertPix = () => {
  if (!savedPix.value) return;
  insertText(formatPixCard(savedPix.value));
};

const insertContact = () => {
  const text = formatContactCard(contactForm);
  if (!text) return;
  insertText(text);
  contactForm.name = '';
  contactForm.phone = '';
};

const insertEvent = () => {
  const text = formatEventCard(eventForm);
  if (!text) return;
  insertText(text);
  Object.assign(eventForm, { name: '', date: '', time: '', place: '' });
};

const canInsertContact = computed(
  () => contactForm.name.trim() && contactForm.phone.trim()
);
const canInsertEvent = computed(() => eventForm.name.trim() && eventForm.date);

defineExpose({ close });
</script>

<template>
  <div
    v-on-click-outside="close"
    class="rotta-attach"
    @keydown.esc.stop="close"
  >
    <button
      type="button"
      class="rotta-attach__trigger"
      :class="{ 'is-open': isOpen }"
      :disabled="disabled"
      :aria-label="COPY.trigger"
      :title="COPY.trigger"
      :aria-expanded="isOpen"
      data-test="attach-menu-trigger"
      @click="toggle"
    >
      <span class="i-lucide-plus size-5" aria-hidden="true" />
    </button>
    <input
      ref="fileInput"
      type="file"
      class="hidden"
      :accept="currentAccept"
      :multiple="multiple"
      data-test="attach-menu-file"
      @change="onFilesPicked"
    />
    <Transition name="rotta-attach-pop">
      <div
        v-if="isOpen"
        ref="panelRef"
        class="rotta-attach__panel"
        :class="{ 'is-form': view !== 'menu' }"
        role="dialog"
      >
        <ul v-if="view === 'menu'" class="rotta-attach__list" role="menu">
          <li v-for="option in OPTIONS" :key="option.key">
            <button
              type="button"
              role="menuitem"
              class="rotta-attach__item"
              :data-test="`attach-${option.key}`"
              @click="selectOption(option)"
            >
              <span
                class="rotta-attach__icon"
                :style="{ '--attach-color': option.color }"
              >
                <span
                  class="size-[18px]"
                  :class="
                    option.key === 'signing' && isLoadingVideo
                      ? 'i-lucide-loader-circle animate-spin'
                      : option.icon
                  "
                />
              </span>
              {{ option.label }}
            </button>
          </li>
        </ul>

        <form
          v-else-if="view === 'pix'"
          class="rotta-attach__form"
          @submit.prevent="showPixForm ? savePix() : insertPix()"
        >
          <header class="rotta-attach__form-head">
            <button
              type="button"
              class="rotta-attach__back"
              :aria-label="COPY.back"
              @click="view = 'menu'"
            >
              <span class="i-lucide-arrow-left size-4" />
            </button>
            <h3>{{ COPY.pixTitle }}</h3>
          </header>
          <template v-if="showPixForm">
            <p class="rotta-attach__hint">{{ COPY.pixHint }}</p>
            <label class="rotta-attach__field">
              <span>{{ COPY.pixKey }}</span>
              <input
                v-model="pixForm.key"
                :placeholder="COPY.pixKeyPlaceholder"
                data-test="pix-key"
                required
              />
            </label>
            <label class="rotta-attach__field">
              <span>{{ COPY.pixHolder }}</span>
              <input
                v-model="pixForm.holder"
                :placeholder="COPY.pixHolderPlaceholder"
              />
            </label>
            <div class="rotta-attach__actions">
              <button
                v-if="savedPix"
                type="button"
                class="rotta-attach__ghost"
                @click="isEditingPix = false"
              >
                {{ COPY.cancel }}
              </button>
              <button
                type="submit"
                class="rotta-attach__primary"
                :disabled="!pixForm.key.trim() || isSaving"
                data-test="pix-save"
              >
                {{ COPY.savePix }}
              </button>
            </div>
          </template>
          <template v-else>
            <div class="rotta-attach__pix-card" data-test="pix-card">
              <span class="rotta-attach__pix-key">{{ savedPix.key }}</span>
              <span v-if="savedPix.holder" class="rotta-attach__pix-holder">
                {{ savedPix.holder }}
              </span>
            </div>
            <div class="rotta-attach__actions">
              <button
                type="button"
                class="rotta-attach__ghost"
                @click="startEditingPix"
              >
                {{ COPY.changePix }}
              </button>
              <button
                type="submit"
                class="rotta-attach__primary"
                data-test="pix-insert"
              >
                {{ COPY.insert }}
              </button>
            </div>
          </template>
        </form>

        <form
          v-else-if="view === 'contact'"
          class="rotta-attach__form"
          @submit.prevent="insertContact"
        >
          <header class="rotta-attach__form-head">
            <button
              type="button"
              class="rotta-attach__back"
              :aria-label="COPY.back"
              @click="view = 'menu'"
            >
              <span class="i-lucide-arrow-left size-4" />
            </button>
            <h3>{{ COPY.contactTitle }}</h3>
          </header>
          <label class="rotta-attach__field">
            <span>{{ COPY.contactName }}</span>
            <input v-model="contactForm.name" required />
          </label>
          <label class="rotta-attach__field">
            <span>{{ COPY.contactPhone }}</span>
            <input
              v-model="contactForm.phone"
              type="tel"
              :placeholder="COPY.contactPhonePlaceholder"
              required
            />
          </label>
          <div class="rotta-attach__actions">
            <button
              type="submit"
              class="rotta-attach__primary"
              :disabled="!canInsertContact"
            >
              {{ COPY.insert }}
            </button>
          </div>
        </form>

        <form
          v-else-if="view === 'event'"
          class="rotta-attach__form"
          @submit.prevent="insertEvent"
        >
          <header class="rotta-attach__form-head">
            <button
              type="button"
              class="rotta-attach__back"
              :aria-label="COPY.back"
              @click="view = 'menu'"
            >
              <span class="i-lucide-arrow-left size-4" />
            </button>
            <h3>{{ COPY.eventTitle }}</h3>
          </header>
          <label class="rotta-attach__field">
            <span>{{ COPY.eventName }}</span>
            <input
              v-model="eventForm.name"
              :placeholder="COPY.eventNamePlaceholder"
              required
            />
          </label>
          <div class="rotta-attach__row">
            <label class="rotta-attach__field">
              <span>{{ COPY.eventDate }}</span>
              <input v-model="eventForm.date" type="date" required />
            </label>
            <label class="rotta-attach__field">
              <span>{{ COPY.eventTime }}</span>
              <input v-model="eventForm.time" type="time" />
            </label>
          </div>
          <label class="rotta-attach__field">
            <span>{{ COPY.eventPlace }}</span>
            <input
              v-model="eventForm.place"
              :placeholder="COPY.eventPlacePlaceholder"
            />
          </label>
          <div class="rotta-attach__actions">
            <button
              type="submit"
              class="rotta-attach__primary"
              :disabled="!canInsertEvent"
            >
              {{ COPY.insert }}
            </button>
          </div>
        </form>
      </div>
    </Transition>
  </div>
</template>

<style scoped>
.rotta-attach {
  position: relative;
  display: flex;
}

.rotta-attach__trigger {
  display: grid;
  place-items: center;
  width: 2rem;
  height: 2rem;
  border-radius: 999px;
  @apply text-n-slate-11;
  transition:
    background-color 120ms ease,
    color 120ms ease,
    transform 160ms ease;
}

.rotta-attach__trigger:hover {
  @apply bg-n-alpha-2 text-n-slate-12;
}

.rotta-attach__trigger.is-open {
  transform: rotate(45deg);
  @apply bg-n-alpha-2 text-n-slate-12;
}

.rotta-attach__trigger:disabled {
  opacity: 0.5;
  cursor: not-allowed;
}

.rotta-attach__trigger:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

.rotta-attach__panel {
  position: absolute;
  bottom: calc(100% + 0.5rem);
  inset-inline-start: 0;
  z-index: 60;
  width: 13.5rem;
  max-height: min(26rem, 70vh);
  overflow-y: auto;
  padding: 0.375rem;
  border-radius: 16px;
  border: 1px solid rgb(var(--slate-4));
  @apply bg-n-background;
  box-shadow:
    0 18px 40px -14px rgb(11 20 26 / 0.35),
    0 2px 6px rgb(11 20 26 / 0.08);
  transform-origin: bottom left;
}

.rotta-attach__panel.is-form {
  width: 18rem;
}

.rotta-attach__list {
  margin: 0;
  padding: 0;
  list-style: none;
}

.rotta-attach__item {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  width: 100%;
  height: 2.625rem;
  padding: 0 0.5rem;
  border-radius: 10px;
  font-size: 0.875rem;
  text-align: start;
  @apply text-n-slate-12;
}

.rotta-attach__item:hover,
.rotta-attach__item:focus-visible {
  outline: none;
  @apply bg-n-alpha-2;
}

.rotta-attach__icon {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 1.75rem;
  height: 1.75rem;
  border-radius: 999px;
  color: var(--attach-color);
  background: color-mix(in srgb, var(--attach-color) 14%, transparent);
}

.rotta-attach__form {
  display: grid;
  gap: 0.625rem;
  padding: 0.25rem 0.375rem 0.375rem;
}

.rotta-attach__form-head {
  display: flex;
  align-items: center;
  gap: 0.375rem;
}

.rotta-attach__form-head h3 {
  margin: 0;
  font-size: 0.9375rem;
  font-weight: 600;
  @apply text-n-slate-12;
}

.rotta-attach__back {
  display: grid;
  place-items: center;
  width: 1.75rem;
  height: 1.75rem;
  border-radius: 999px;
  @apply text-n-slate-11 hover:bg-n-alpha-2;
}

.rotta-attach__hint {
  margin: 0;
  font-size: 0.75rem;
  line-height: 1.4;
  @apply text-n-slate-11;
}

.rotta-attach__row {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.5rem;
}

.rotta-attach__field {
  display: grid;
  gap: 0.25rem;
  margin: 0;
  font-size: 0.75rem;
  font-weight: 500;
  @apply text-n-slate-11;
}

.rotta-attach__field input {
  height: 2.125rem;
  margin: 0;
  padding: 0 0.625rem;
  border-radius: 9px;
  font-size: 0.8125rem;
  font-weight: 400;
  border: 1px solid rgb(var(--slate-5));
  @apply bg-n-solid-1 text-n-slate-12;
}

.rotta-attach__field input:focus {
  outline: none;
  border-color: rgb(var(--brand));
  box-shadow: 0 0 0 3px rgb(var(--brand) / 0.16);
}

.rotta-attach__actions {
  display: flex;
  justify-content: flex-end;
  gap: 0.5rem;
  margin-top: 0.125rem;
}

.rotta-attach__primary,
.rotta-attach__ghost {
  height: 2rem;
  padding: 0 0.875rem;
  border-radius: 999px;
  font-size: 0.8125rem;
  font-weight: 600;
}

.rotta-attach__primary {
  color: #fff;
  background: #25a35a;
}

.rotta-attach__primary:hover {
  background: #1e8b4c;
}

.rotta-attach__primary:disabled {
  opacity: 0.5;
  cursor: not-allowed;
}

.rotta-attach__ghost {
  @apply text-n-slate-11 hover:bg-n-alpha-2;
}

.rotta-attach__pix-card {
  display: grid;
  gap: 0.125rem;
  padding: 0.625rem 0.75rem;
  border-radius: 12px;
  border: 1px solid color-mix(in srgb, #32bcad 35%, transparent);
  background: color-mix(in srgb, #32bcad 9%, transparent);
}

.rotta-attach__pix-key {
  font-size: 0.875rem;
  font-weight: 600;
  word-break: break-all;
  @apply text-n-slate-12;
}

.rotta-attach__pix-holder {
  font-size: 0.75rem;
  @apply text-n-slate-11;
}

.rotta-attach-pop-enter-active,
.rotta-attach-pop-leave-active {
  transition:
    opacity 140ms ease,
    transform 140ms ease;
}

.rotta-attach-pop-enter-from,
.rotta-attach-pop-leave-to {
  opacity: 0;
  transform: translateY(6px) scale(0.97);
}

@media (prefers-reduced-motion: reduce) {
  .rotta-attach__trigger,
  .rotta-attach-pop-enter-active,
  .rotta-attach-pop-leave-active {
    transition: none;
  }
}
</style>
