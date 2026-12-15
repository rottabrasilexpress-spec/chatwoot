<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import MessagePreview from 'dashboard/components/widgets/conversation/MessagePreview.vue';

// The message being answered, shown above the composer like WhatsApp: who
// wrote it, two lines of it, its picture, and a close button.
const props = defineProps({
  message: {
    type: Object,
    required: true,
  },
});

const emit = defineEmits(['dismiss']);
const { t } = useI18n();

const isOurs = computed(() =>
  [1, 'outgoing', 3, 'template'].includes(
    props.message?.message_type ?? props.message?.messageType
  )
);

const author = computed(() => {
  if (isOurs.value) return t('CONVERSATION.REPLYBOX.REPLY_TO_YOU');
  return (
    props.message?.sender?.name ||
    props.message?.sender?.available_name ||
    t('CONVERSATION.CONTACT')
  );
});

const thumb = computed(() => {
  const first = props.message?.attachments?.[0];
  if (!first) return '';
  const type = first.file_type ?? first.fileType;
  if (!['image', 'video'].includes(type)) return '';
  return first.thumb_url || first.thumbUrl || first.data_url || first.dataUrl;
});
</script>

<template>
  <div
    class="rotta-reply-bar"
    :class="{ 'rotta-reply-bar--ours': isOurs }"
    role="group"
    :aria-label="t('CONVERSATION.REPLYBOX.REPLYING_TO')"
  >
    <span class="rotta-reply-bar__icon i-lucide-reply" aria-hidden="true" />
    <div class="rotta-reply-bar__quote">
      <span class="rotta-reply-bar__label">
        {{ t('CONVERSATION.REPLYBOX.REPLYING_TO') }}
        <strong class="rotta-reply-bar__author">{{ author }}</strong>
      </span>
      <MessagePreview
        :message="message"
        :show-message-type="false"
        :default-empty-message="t('CONVERSATION.REPLY_MESSAGE_NOT_FOUND')"
        class="rotta-reply-bar__excerpt"
      />
    </div>
    <img
      v-if="thumb"
      :src="thumb"
      alt=""
      class="rotta-reply-bar__thumb"
      loading="lazy"
    />
    <button
      type="button"
      class="rotta-reply-bar__close"
      :aria-label="t('CONVERSATION.REPLYBOX.DISMISS_REPLY')"
      :title="t('CONVERSATION.REPLYBOX.DISMISS_REPLY')"
      @click.stop="emit('dismiss')"
    >
      <span class="i-lucide-x size-4" aria-hidden="true" />
    </button>
  </div>
</template>

<style scoped>
.rotta-reply-bar {
  --reply-accent: rgb(var(--blue-11));
  display: flex;
  align-items: center;
  gap: 0.625rem;
  min-width: 0;
  margin-top: 0.5rem;
  padding: 0.5rem 0.375rem 0.5rem 0.75rem;
  background: rgb(var(--slate-12) / 0.06);
  border-radius: 0.75rem;
  box-shadow: inset 0 0 0 1px rgb(var(--slate-12) / 0.06);
  animation: rotta-reply-in 180ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rotta-reply-bar--ours {
  --reply-accent: rgb(var(--teal-11));
}

.rotta-reply-bar__icon {
  flex: 0 0 auto;
  width: 1.125rem;
  height: 1.125rem;
  color: var(--reply-accent);
}

.rotta-reply-bar__quote {
  display: flex;
  flex: 1 1 auto;
  flex-direction: column;
  gap: 0.125rem;
  min-width: 0;
  padding-inline-start: 0.625rem;
  border-inline-start: 3px solid var(--reply-accent);
}

.rotta-reply-bar__label {
  overflow: hidden;
  font-size: 0.75rem;
  line-height: 1.1rem;
  color: rgb(var(--slate-11));
  white-space: nowrap;
  text-overflow: ellipsis;
}

.rotta-reply-bar__author {
  font-weight: 600;
  color: var(--reply-accent);
}

.rotta-reply-bar__excerpt {
  display: -webkit-box !important;
  overflow: hidden;
  font-size: 0.8125rem;
  line-height: 1.2rem;
  color: rgb(var(--slate-12));
  white-space: normal;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
}

.rotta-reply-bar__thumb {
  flex: 0 0 auto;
  width: 2.75rem;
  height: 2.75rem;
  object-fit: cover;
  border-radius: 0.5rem;
}

.rotta-reply-bar__close {
  display: grid;
  flex: 0 0 auto;
  width: 2rem;
  height: 2rem;
  place-items: center;
  color: rgb(var(--slate-11));
  background: transparent;
  border: 0;
  border-radius: 999px;
  cursor: pointer;
  transition: background-color 150ms ease;
}

.rotta-reply-bar__close:hover {
  color: rgb(var(--slate-12));
  background: rgb(var(--slate-12) / 0.08);
}

.rotta-reply-bar__close:active {
  background: rgb(var(--slate-12) / 0.14);
}

.rotta-reply-bar__close:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 1px;
}

@keyframes rotta-reply-in {
  from {
    opacity: 0;
    transform: translateY(6px);
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-reply-bar {
    animation-duration: 1ms;
  }
}
</style>
