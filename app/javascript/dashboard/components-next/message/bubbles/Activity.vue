<script setup>
import { computed } from 'vue';
import { messageTimestamp } from 'shared/helpers/timeHelper';
import BaseBubble from './Base.vue';
import { useMessageContext } from '../provider.js';
import HubActivityNote from 'dashboard/components-next/RottaHub/HubActivityNote.vue';
import { readTimelineNote } from 'dashboard/helper/rottaTimeline';

const { content, createdAt, contentAttributes } = useMessageContext();

const readableTime = computed(() => messageTimestamp(createdAt.value, 'Pp'));
// Contract, payment, dates...: the company's own lines are cards. The ordinary
// ones (assignments, status) stay a quiet pill.
const isNote = computed(
  () => readTimelineNote(content.value, contentAttributes?.value).length > 0
);
</script>

<template>
  <HubActivityNote
    v-if="isNote"
    :content="content"
    :attributes="contentAttributes"
    :created-at="createdAt"
    data-bubble-name="activity-note"
  />
  <BaseBubble
    v-else
    v-tooltip.top="readableTime"
    class="px-3 py-1 !rounded-xl flex min-w-0 items-center gap-2"
    data-bubble-name="activity"
  >
    <span :title="content">{{ content }}</span>
  </BaseBubble>
</template>
