<script setup>
import { computed } from 'vue';
import Icon from 'next/icon/Icon.vue';
import { useI18n } from 'vue-i18n';
import { useMessageContext } from './provider.js';
import { hasOneDayPassed } from 'shared/helpers/timeHelper';
import { ORIENTATION, MESSAGE_STATUS } from './constants';

defineProps({
  // Provider's reason, when it sent one; failed messages may have none.
  error: { type: String, default: '' },
});

const emit = defineEmits(['retry']);

const { orientation, status, createdAt, content, attachments } =
  useMessageContext();

const { t } = useI18n();

const canRetry = computed(() => {
  const hasContent = content.value !== null;
  const hasAttachments = attachments.value && attachments.value.length > 0;
  return !hasOneDayPassed(createdAt.value) && (hasContent || hasAttachments);
});
</script>

<template>
  <div
    class="rotta-message-error text-xs text-n-ruby-11 flex items-center gap-1.5"
  >
    <span class="i-lucide-circle-alert size-3.5" aria-hidden="true" />
    <span>{{ t('CHAT_LIST.FAILED_TO_SEND') }}</span>
    <div v-if="error" class="relative group">
      <div
        class="rounded-md size-5 grid place-content-center cursor-help text-n-slate-10 hover:text-n-slate-12"
        tabindex="0"
        :aria-label="error"
      >
        <Icon icon="i-lucide-info" class="size-[14px]" />
      </div>
      <div
        class="absolute z-10 bg-n-solid-1 px-3 py-2.5 rounded-xl text-n-slate-12 bottom-6 w-56 text-xs shadow-[var(--mac-shadow-pop)] border border-[var(--mac-hairline)] opacity-0 invisible group-hover:opacity-100 group-hover:visible group-focus-within:opacity-100 group-focus-within:visible transition-opacity duration-150 break-words"
        :class="{
          'ltr:left-0 rtl:right-0': orientation === ORIENTATION.LEFT,
          'ltr:right-0 rtl:left-0': orientation === ORIENTATION.RIGHT,
        }"
      >
        {{ error }}
      </div>
    </div>
    <button
      v-if="canRetry"
      type="button"
      :disabled="status !== MESSAGE_STATUS.FAILED"
      class="inline-flex items-center gap-1 h-6 px-2 rounded-full text-n-ruby-11 bg-n-ruby-9/10 hover:bg-n-ruby-9/20 transition-colors duration-150 disabled:opacity-50"
      :aria-label="t('ROTTA_MESSAGE.STATUS.RETRY')"
      @click="emit('retry')"
    >
      <Icon icon="i-lucide-refresh-ccw" class="size-3" />
      <span>{{ t('ROTTA_MESSAGE.STATUS.RETRY') }}</span>
    </button>
  </div>
</template>
