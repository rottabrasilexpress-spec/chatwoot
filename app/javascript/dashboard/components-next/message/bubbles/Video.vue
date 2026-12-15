<script setup>
import { computed } from 'vue';
import BaseBubble from './Base.vue';
import VideoChip from '../chips/Video.vue';
import { useMessageContext } from '../provider.js';
import { ATTACHMENT_TYPES } from '../constants';

const emit = defineEmits(['error']);
const { attachments } = useMessageContext();

const attachment = computed(() => {
  return attachments.value[0];
});

const isReel = computed(() => {
  return attachment.value.fileType === ATTACHMENT_TYPES.IG_REEL;
});
</script>

<template>
  <BaseBubble class="overflow-hidden p-1" data-bubble-name="image">
    <VideoChip
      :attachment="attachment"
      :is-reel="isReel"
      @error="emit('error')"
    />
  </BaseBubble>
</template>
