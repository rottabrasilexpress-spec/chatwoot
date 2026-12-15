<script>
import EmojiOrIcon from 'shared/components/EmojiOrIcon.vue';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import InlineInput from 'dashboard/components-next/inline-input/InlineInput.vue';

// One row of the contact card: label over value, with Copiar and edit on the
// right. displayValue is what the team reads and copies ("83999727929");
// value stays the stored one ("+5583999727929"), the one edited.
export default {
  components: {
    EmojiOrIcon,
    InlineInput,
  },
  props: {
    href: { type: String, default: '' },
    icon: { type: String, required: true },
    emoji: { type: String, required: true },
    value: { type: String, default: '' },
    displayValue: { type: String, default: '' },
    showCopy: { type: Boolean, default: false },
    editable: { type: Boolean, default: false },
    title: { type: String, default: '' },
    html: { type: Boolean, default: false },
  },
  emits: ['update'],
  data() {
    return {
      isEditing: false,
      editValue: '',
      copied: false,
    };
  },
  computed: {
    addLabel() {
      return 'Adicionar';
    },
    shown() {
      return this.displayValue || this.value;
    },
  },
  beforeUnmount() {
    clearTimeout(this.copiedTimer);
  },
  methods: {
    async onCopy() {
      await copyTextToClipboard(this.shown);
      this.copied = true;
      clearTimeout(this.copiedTimer);
      this.copiedTimer = setTimeout(() => {
        this.copied = false;
      }, 1600);
    },
    startEditing() {
      if (!this.editable) return;
      this.editValue = this.value || '';
      this.isEditing = true;
      this.$nextTick(() => {
        this.$refs.editInput?.focus();
      });
    },
    saveEdit() {
      if (!this.isEditing) return;
      this.isEditing = false;
      const trimmed = this.editValue.trim();
      if (trimmed !== (this.value || '')) {
        this.$emit('update', trimmed);
      }
    },
    cancelEdit() {
      this.isEditing = false;
    },
  },
};
</script>

<template>
  <div class="rotta-info-row" :class="{ 'rotta-info-row--editing': isEditing }">
    <span class="rotta-info-row__icon" aria-hidden="true">
      <EmojiOrIcon :icon="icon" :emoji="emoji" icon-size="15" />
    </span>
    <div class="rotta-info-row__body">
      <span class="rotta-info-row__label">{{ title }}</span>
      <InlineInput
        v-if="isEditing"
        ref="editInput"
        v-model="editValue"
        :placeholder="title"
        custom-input-class="!text-[0.8125rem]"
        @enter-press="saveEdit"
        @escape-press="cancelEdit"
        @blur="saveEdit"
      />
      <a
        v-else-if="value && href"
        :href="href"
        class="rotta-info-row__value"
        :title="shown"
      >
        {{ shown }}
      </a>
      <span
        v-else-if="value && html"
        v-dompurify-html="shown"
        class="rotta-info-row__value"
      />
      <span v-else-if="value" class="rotta-info-row__value" :title="shown">
        {{ shown }}
      </span>
      <button
        v-else-if="editable"
        type="button"
        class="rotta-info-row__value rotta-info-row__value--add"
        @click="startEditing"
      >
        {{ addLabel }}
      </button>
      <span v-else class="rotta-info-row__value rotta-info-row__value--empty">
        {{ $t('CONTACT_PANEL.NOT_AVAILABLE') }}
      </span>
    </div>
    <div v-if="!isEditing" class="rotta-info-row__actions">
      <button
        v-if="editable && value"
        type="button"
        class="rotta-info-row__edit"
        :aria-label="`Editar ${title}`"
        :title="`Editar ${title}`"
        @click="startEditing"
      >
        <span class="i-lucide-pencil size-3.5" aria-hidden="true" />
      </button>
      <button
        v-if="showCopy && value"
        type="button"
        class="rotta-info-row__copy"
        :class="{ 'rotta-info-row__copy--done': copied }"
        :aria-label="`Copiar ${title}: ${shown}`"
        @click="onCopy"
      >
        <span
          :class="copied ? 'i-lucide-check' : 'i-lucide-copy'"
          class="size-3.5"
          aria-hidden="true"
        />
        <span aria-live="polite">{{ copied ? 'Copiado' : 'Copiar' }}</span>
      </button>
    </div>
  </div>
</template>

<style scoped>
.rotta-info-row {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  min-height: 3.25rem;
  padding: 0.5rem 0.75rem;
  position: relative;
}

.rotta-info-row + .rotta-info-row::before {
  content: '';
  position: absolute;
  top: 0;
  right: 0;
  left: 3.25rem;
  @apply border-t border-n-weak;
}

.rotta-info-row__icon {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 1.75rem;
  height: 1.75rem;
  border-radius: 0.5rem;
  @apply bg-n-alpha-2 text-n-slate-11;
}

.rotta-info-row__body {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
  gap: 0.0625rem;
}

.rotta-info-row__label {
  @apply text-n-slate-10;
  font-size: 0.6875rem;
  font-weight: 500;
  line-height: 1rem;
}

.rotta-info-row__value {
  overflow: hidden;
  @apply text-n-slate-12;
  font-size: 0.8125rem;
  font-weight: 500;
  font-variant-numeric: tabular-nums;
  letter-spacing: 0.01em;
  line-height: 1.25rem;
  text-align: start;
  text-overflow: ellipsis;
  white-space: nowrap;
}

a.rotta-info-row__value:hover {
  @apply text-n-brand;
}

.rotta-info-row__value--empty {
  @apply text-n-slate-10;
  font-weight: 400;
}

.rotta-info-row__value--add {
  padding: 0;
  @apply text-n-brand;
  background: transparent;
  border: 0;
  cursor: pointer;
}

.rotta-info-row__actions {
  display: flex;
  flex-shrink: 0;
  align-items: center;
  gap: 0.25rem;
}

.rotta-info-row__edit,
.rotta-info-row__copy {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  border: 0;
  cursor: pointer;
  transition:
    background-color 0.15s ease,
    color 0.15s ease,
    opacity 0.15s ease;
}

.rotta-info-row__edit {
  width: 1.75rem;
  height: 1.75rem;
  border-radius: 0.5rem;
  @apply text-n-slate-10;
  background: transparent;
  opacity: 0;
}

.rotta-info-row:hover .rotta-info-row__edit,
.rotta-info-row__edit:focus-visible {
  opacity: 1;
}

.rotta-info-row__edit:hover {
  @apply bg-n-alpha-2 text-n-slate-12;
}

.rotta-info-row__copy {
  gap: 0.3rem;
  min-width: 4.75rem;
  height: 1.75rem;
  padding: 0 0.65rem;
  border-radius: 999px;
  @apply text-n-brand;
  background: rgb(var(--brand) / 0.1);
  font-size: 0.75rem;
  font-weight: 600;
}

.rotta-info-row__copy:hover {
  background: rgb(var(--brand) / 0.18);
}

.rotta-info-row__copy:active {
  transform: scale(0.97);
}

.rotta-info-row__copy--done,
.rotta-info-row__copy--done:hover {
  color: #0f8a5f;
  background: rgb(15 138 95 / 0.12);
}

.rotta-info-row__edit:focus-visible,
.rotta-info-row__copy:focus-visible,
.rotta-info-row__value--add:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

@media (hover: none) {
  .rotta-info-row__edit {
    opacity: 1;
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-info-row__edit,
  .rotta-info-row__copy {
    transition: none;
  }
}
</style>
