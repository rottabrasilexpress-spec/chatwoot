<script setup>
import { computed, ref, watch } from 'vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { emitter } from 'shared/helpers/mitt';

const props = defineProps({
  brief: { type: Object, required: true },
  conversationId: { type: [Number, String], required: true },
});

const draft = ref('');
const used = ref(false);
watch(
  () => props.brief.version,
  () => {
    draft.value = props.brief.result?.draft || '';
    used.value = false;
  },
  { immediate: true }
);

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
          v-for="(topic, index) in brief.result.topics"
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
      <label class="rotta-brief__draft">
        <span>{{ $t('CONVERSATION.COPILOT.SUGGESTED_REPLY') }}</span>
        <textarea v-model="draft" rows="4" @input="used = false" />
      </label>
      <p v-if="hasPlaceholders" class="rotta-brief__warn">
        {{ $t('CONVERSATION.AUTOMATIC_BRIEF.FILL_PLACEHOLDERS') }}
      </p>
      <div class="rotta-brief__actions">
        <Button
          :label="$t('CONVERSATION.AUTOMATIC_BRIEF.APPROVE')"
          :disabled="hasPlaceholders || !draft.trim() || used"
          sm
          @click="approveDraft"
        />
        <span v-if="used" role="status" class="rotta-brief__done">
          {{ $t('CONVERSATION.AUTOMATIC_BRIEF.INSERTED') }}
        </span>
      </div>
    </template>
  </section>
</template>

<style scoped>
.rotta-brief {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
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
  border-radius: 0.75rem;
}

.rotta-brief__topic {
  padding: 0.75rem 0.875rem;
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
  font-weight: 500;
}

.rotta-brief__answer {
  padding-left: 0.625rem;
  @apply text-n-slate-11;
  border-left: 2px solid rgb(15 138 95 / 0.35);
}

.rotta-brief__draft {
  display: flex;
  flex-direction: column;
  gap: 0.3rem;
}

.rotta-brief__draft span {
  @apply text-n-slate-11;
  font-size: 0.75rem;
  font-weight: 600;
}

.rotta-brief__draft textarea {
  width: 100%;
  margin: 0;
  padding: 0.6rem 0.75rem;
  @apply text-n-slate-12 bg-n-solid-1 border border-n-strong;
  border-radius: 0.75rem;
  font-size: 0.8125rem;
  line-height: 1.45;
  resize: vertical;
}

.rotta-brief__draft textarea:focus {
  border-color: #2781f6;
  outline: none;
  box-shadow: 0 0 0 3px rgb(39 129 246 / 0.16);
}

.rotta-brief__warn {
  color: #b45309;
  font-size: 0.75rem;
}

.rotta-brief__actions {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
}

.rotta-brief__done {
  color: #0f8a5f;
  font-size: 0.75rem;
}
</style>
