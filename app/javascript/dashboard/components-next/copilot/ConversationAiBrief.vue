<script setup>
import { computed, nextTick, onMounted, ref, watch } from 'vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { emitter } from 'shared/helpers/mitt';

const props = defineProps({
  brief: { type: Object, required: true },
  conversationId: { type: [Number, String], required: true },
});

const draft = ref('');
const used = ref(false);
const draftField = ref(null);

// The draft grows with its text: no scroll inside the panel's scroll.
// Browsers without field-sizing get the height from the content.
const fitDraft = () => {
  const field = draftField.value;
  if (!field || window.CSS?.supports?.('field-sizing', 'content')) return;
  field.style.height = 'auto';
  if (field.scrollHeight) field.style.height = `${field.scrollHeight + 2}px`;
};

watch(
  () => props.brief.version,
  () => {
    draft.value = props.brief.result?.draft || '';
    used.value = false;
    nextTick(fitDraft);
  },
  { immediate: true }
);
onMounted(fitDraft);

const hasPlaceholders = computed(() => /\[[^\]\n]+\]/.test(draft.value));

const approveDraft = () => {
  if (used.value || hasPlaceholders.value || !draft.value.trim()) return;
  emitter.emit(BUS_EVENTS.INSERT_CONVERSATION_AI_BRIEF_DRAFT, {
    conversationId: props.conversationId,
    text: draft.value.trim(),
    onInserted: () => {
      used.value = true;
    },
  });
};
</script>

<template>
  <section class="rotta-brief">
    <p v-if="brief.state === 'failed'" role="status" class="rotta-brief__error">
      {{ $t('CONVERSATION.AUTOMATIC_BRIEF.ERROR') }}
    </p>
    <template v-else>
      <ol class="rotta-brief__topics">
        <li
          v-for="(topic, index) in brief.result?.topics || []"
          :key="index"
          class="rotta-brief__topic"
        >
          <p class="rotta-brief__label">
            {{ $t('CONVERSATION.AUTOMATIC_BRIEF.REQUEST') }}
          </p>
          <p class="rotta-brief__request">{{ topic.request }}</p>
          <p class="rotta-brief__label rotta-brief__label--next">
            {{ $t('CONVERSATION.AUTOMATIC_BRIEF.NEXT_STEP') }}
          </p>
          <p class="rotta-brief__answer">{{ topic.answer }}</p>
        </li>
      </ol>
      <div class="rotta-brief__draft">
        <label class="rotta-brief__draft-label" for="rotta-brief-draft">
          <i class="i-lucide-message-square-text size-3.5" aria-hidden="true" />
          {{ $t('CONVERSATION.COPILOT.SUGGESTED_REPLY') }}
        </label>
        <textarea
          id="rotta-brief-draft"
          ref="draftField"
          v-model="draft"
          rows="3"
          @input="
            used = false;
            fitDraft();
          "
        />
        <p v-if="hasPlaceholders" class="rotta-brief__warn">
          <i class="i-lucide-triangle-alert size-3.5" aria-hidden="true" />
          {{ $t('CONVERSATION.AUTOMATIC_BRIEF.FILL_PLACEHOLDERS') }}
        </p>
        <div class="rotta-brief__actions">
          <span v-if="used" role="status" class="rotta-brief__done">
            <i class="i-lucide-check size-3.5" aria-hidden="true" />
            {{ $t('CONVERSATION.AUTOMATIC_BRIEF.INSERTED') }}
          </span>
          <Button
            :label="$t('CONVERSATION.AUTOMATIC_BRIEF.APPROVE')"
            :disabled="hasPlaceholders || !draft.trim() || used"
            sm
            @click="approveDraft"
          />
        </div>
      </div>
    </template>
  </section>
</template>

<style scoped>
.rotta-brief {
  display: flex;
  flex-direction: column;
  gap: 1rem;
  @apply text-n-slate-12;
}

.rotta-brief p {
  margin: 0;
}

.rotta-brief__error {
  @apply text-n-ruby-11;
  font-size: 0.8125rem;
}

.rotta-brief__topics {
  display: flex;
  flex-direction: column;
  margin: 0;
  padding: 0;
  overflow: hidden;
  list-style: none;
  @apply bg-n-solid-1 border border-n-weak;
  border-radius: 0.875rem;
}

.rotta-brief__topic {
  padding: 0.8125rem 0.9375rem;
}

.rotta-brief__topic + .rotta-brief__topic {
  @apply border-t border-n-weak;
}

.rotta-brief__label {
  @apply text-n-slate-10;
  font-size: 0.6875rem;
  font-weight: 600;
  line-height: 1rem;
}

.rotta-brief__label--next {
  margin-top: 0.5rem !important;
  color: #0f8a5f;
}

.rotta-brief__request,
.rotta-brief__answer {
  font-size: 0.8125rem;
  line-height: 1.45;
  overflow-wrap: anywhere;
}

.rotta-brief__request {
  font-weight: 600;
}

.rotta-brief__answer {
  padding-left: 0.625rem;
  @apply text-n-slate-11;
  border-left: 2px solid rgb(15 138 95 / 0.35);
}

.rotta-brief__draft {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  padding: 0.75rem;
  border-radius: 0.875rem;
  background: rgb(var(--brand) / 0.06);
  border: 1px solid rgb(var(--brand) / 0.18);
}

.rotta-brief__draft-label {
  display: inline-flex;
  align-items: center;
  gap: 0.35rem;
  color: #1f6fd6;
  font-size: 0.75rem;
  font-weight: 600;
}

.rotta-brief__draft textarea {
  width: 100%;
  /* _base.scss fixes every textarea at h-16; the draft sizes to its text. */
  height: auto;
  min-height: 4.5rem;
  margin: 0;
  padding: 0.625rem 0.75rem;
  @apply text-n-slate-12 bg-n-solid-1 border border-n-weak;
  border-radius: 0.625rem;
  font-size: 0.8125rem;
  line-height: 1.5;
  overflow: hidden;
  resize: none;
  field-sizing: content;
}

.rotta-brief__draft textarea:focus {
  border-color: rgb(var(--brand));
  outline: none;
  box-shadow: 0 0 0 3px rgb(var(--brand) / 0.16);
}

.rotta-brief__warn {
  display: inline-flex;
  align-items: flex-start;
  gap: 0.35rem;
  color: #b45309;
  font-size: 0.75rem;
  line-height: 1.35;
}

.rotta-brief__actions {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: flex-end;
  gap: 0.5rem;
}

.rotta-brief__done {
  display: inline-flex;
  flex: 1;
  align-items: center;
  gap: 0.3rem;
  min-width: 0;
  color: #0f8a5f;
  font-size: 0.75rem;
  line-height: 1.35;
}
</style>
