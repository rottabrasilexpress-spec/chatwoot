<script setup>
import { computed } from 'vue';
import { emitter } from 'shared/helpers/mitt';
import { useTrack } from 'dashboard/composables';

import { BUS_EVENTS } from 'shared/constants/busEvents';
import { INBOX_TYPES } from 'dashboard/helper/inbox';
import { COPILOT_EVENTS } from 'dashboard/helper/AnalyticsHelper/events';
import MessageFormatter from 'shared/helpers/MessageFormatter.js';

import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  isLastMessage: {
    type: Boolean,
    default: false,
  },
  message: {
    type: Object,
    required: true,
  },
  conversationInboxType: {
    type: String,
    required: true,
  },
});
const hasEmptyMessageContent = computed(() => !props.message?.content);
const suggestedReply = computed(() => props.message?.suggested_reply);

const showUseButton = computed(() => {
  return (
    !hasEmptyMessageContent.value &&
    (suggestedReply.value ||
      (props.message.reply_suggestion && props.isLastMessage))
  );
});

const messageContent = computed(() => {
  const formatter = new MessageFormatter(props.message.content);
  return formatter.formattedMessage;
});

const insertIntoRichEditor = computed(() => {
  return [INBOX_TYPES.WEB, INBOX_TYPES.EMAIL].includes(
    props.conversationInboxType
  );
});

const useCopilotResponse = () => {
  const draft = suggestedReply.value || props.message.content;
  if (insertIntoRichEditor.value) {
    emitter.emit(BUS_EVENTS.INSERT_INTO_RICH_EDITOR, draft);
  } else {
    emitter.emit(BUS_EVENTS.INSERT_INTO_NORMAL_EDITOR, draft);
  }
  useTrack(COPILOT_EVENTS.USE_CAPTAIN_RESPONSE);
};
</script>

<template>
  <div class="flex flex-col gap-1.5 text-n-slate-12 min-w-0">
    <div
      class="flex items-center gap-1.5 text-[0.6875rem] font-semibold leading-4 text-n-slate-10"
    >
      <span
        class="i-lucide-sparkles size-3.5 text-[#7c5cf5]"
        aria-hidden="true"
      />
      {{ message.assistant || $t('CAPTAIN.NAME') }}
    </div>
    <span v-if="hasEmptyMessageContent" class="text-n-ruby-11">
      {{ $t('CAPTAIN.COPILOT.EMPTY_MESSAGE') }}
    </span>
    <div
      v-else
      v-dompurify-html="messageContent"
      class="prose-sm break-words text-[0.8125rem] leading-[1.55]"
    />
    <div
      v-if="suggestedReply"
      class="mt-1 flex flex-col gap-2 rounded-[0.875rem] border border-[rgb(39_129_246/0.18)] bg-[rgb(39_129_246/0.06)] p-3"
    >
      <div
        class="flex items-center gap-1.5 text-xs font-semibold text-[#1f6fd6]"
      >
        <span
          class="i-lucide-message-square-text size-3.5"
          aria-hidden="true"
        />
        {{ $t('CONVERSATION.COPILOT.SUGGESTED_REPLY') }}
      </div>
      <p
        class="m-0 whitespace-pre-wrap break-words rounded-[0.625rem] border border-n-weak bg-n-solid-1 px-3 py-2 text-[0.8125rem] leading-[1.5] text-n-slate-12"
      >
        {{ suggestedReply }}
      </p>
      <div class="flex justify-end">
        <Button
          :label="$t('CONVERSATION.COPILOT.USE_DRAFT')"
          sm
          @click="useCopilotResponse"
        />
      </div>
    </div>
    <div v-else-if="showUseButton" class="flex flex-row mt-1">
      <Button
        :label="$t('CAPTAIN.COPILOT.USE')"
        faded
        sm
        slate
        @click="useCopilotResponse"
      />
    </div>
  </div>
</template>
