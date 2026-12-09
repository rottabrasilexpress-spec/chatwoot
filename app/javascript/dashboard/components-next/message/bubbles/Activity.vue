<script setup>
import { computed } from 'vue';
import { messageTimestamp } from 'shared/helpers/timeHelper';
import BaseBubble from './Base.vue';
import { useMessageContext } from '../provider.js';
import HubActivityNote from 'dashboard/components-next/RottaHub/HubActivityNote.vue';

const { content, createdAt, contentAttributes } = useMessageContext();

const readableTime = computed(() => messageTimestamp(createdAt.value, 'Pp'));
const hubNote = computed(() => contentAttributes?.value?.rottaHub || null);
</script>

<template>
  <BaseBubble
    v-tooltip.top="readableTime"
    class="px-3 py-1 !rounded-xl flex min-w-0 items-center gap-2"
    data-bubble-name="activity"
  >
    <HubActivityNote v-if="hubNote" :content="content" :note="hubNote" />
    <span v-else :title="content">{{ content }}</span>
  </BaseBubble>
</template>
