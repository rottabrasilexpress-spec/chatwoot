<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';

import { useMessageContext } from '../provider.js';
import BaseBubble from './Base.vue';
import Icon from 'next/icon/Icon.vue';

const { attachments } = useMessageContext();
const { t } = useI18n();

const attachment = computed(() => attachments.value[0] || {});
const url = computed(() => attachment.value.dataUrl || '');

const fileName = computed(() => {
  const raw = url.value.substring(url.value.lastIndexOf('/') + 1).split('?')[0];
  if (!raw) return t('CONVERSATION.UNKNOWN_FILE_TYPE');
  try {
    return decodeURIComponent(raw);
  } catch {
    return raw;
  }
});

const extension = computed(() => {
  const parts = fileName.value.split('.');
  return parts.length > 1 ? parts.pop().toLowerCase() : '';
});

// Same colour language as WhatsApp's document badges.
const BADGE_TONES = {
  pdf: 'rotta-doc__badge--pdf',
  doc: 'rotta-doc__badge--doc',
  docx: 'rotta-doc__badge--doc',
  xls: 'rotta-doc__badge--sheet',
  xlsx: 'rotta-doc__badge--sheet',
  csv: 'rotta-doc__badge--sheet',
  ppt: 'rotta-doc__badge--slides',
  pptx: 'rotta-doc__badge--slides',
};
const badgeTone = computed(() => BADGE_TONES[extension.value] || '');

const formatSize = bytes => {
  if (!bytes) return '';
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${Math.round(bytes / 1024)} kB`;
  return `${(bytes / (1024 * 1024)).toFixed(1).replace('.', ',')} MB`;
};

const details = computed(() =>
  [extension.value.toUpperCase(), formatSize(attachment.value.fileSize)]
    .filter(Boolean)
    .join(' • ')
);
</script>

<template>
  <BaseBubble class="p-1" data-bubble-name="document">
    <a
      :href="url"
      target="_blank"
      rel="noreferrer noopener nofollow"
      class="rotta-doc"
      :title="`${$t('CONVERSATION.DOWNLOAD')} ${fileName}`"
    >
      <span class="rotta-doc__badge" :class="badgeTone" aria-hidden="true">
        {{ extension.slice(0, 4) || 'DOC' }}
      </span>
      <span class="rotta-doc__body">
        <span class="rotta-doc__name">{{ fileName }}</span>
        <span v-if="details" class="rotta-doc__info">{{ details }}</span>
      </span>
      <span class="rotta-doc__download" aria-hidden="true">
        <Icon icon="i-lucide-arrow-down-to-line" class="size-4" />
      </span>
    </a>
  </BaseBubble>
</template>

<style scoped>
.rotta-doc {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  box-sizing: border-box;
  width: 18.5rem;
  max-width: 100%;
  padding: 0.625rem 0.75rem 0.625rem 0.625rem;
  color: #111b21;
  text-decoration: none;
  background: rgb(11 20 26 / 0.045);
  border-radius: 9px;
  transition: background-color 120ms ease;
}

.rotta-doc:hover {
  background: rgb(11 20 26 / 0.08);
}

.rotta-doc:focus-visible {
  outline: 2px solid #2781f6;
  outline-offset: 2px;
}

.rotta-doc__badge {
  display: grid;
  flex: 0 0 auto;
  width: 2.125rem;
  height: 2.625rem;
  place-items: center;
  color: #fff;
  font-size: 0.5625rem;
  font-weight: 700;
  text-transform: uppercase;
  background: #8696a0;
  border-radius: 5px;
  box-shadow: inset 0 -2px 0 rgb(0 0 0 / 0.12);
}

.rotta-doc__badge--pdf {
  background: #e5483f;
}

.rotta-doc__badge--doc {
  background: #2b6fdc;
}

.rotta-doc__badge--sheet {
  background: #1f8f4e;
}

.rotta-doc__badge--slides {
  background: #e0751f;
}

.rotta-doc__body {
  display: flex;
  flex: 1 1 auto;
  min-width: 0;
  flex-direction: column;
  gap: 0.125rem;
}

.rotta-doc__name {
  overflow: hidden;
  font-size: 0.875rem;
  line-height: 1.3;
  white-space: nowrap;
  text-overflow: ellipsis;
}

.rotta-doc__info {
  color: #667781;
  font-size: 0.6875rem;
  font-variant-numeric: tabular-nums;
}

.rotta-doc__download {
  display: grid;
  flex: 0 0 auto;
  width: 2rem;
  height: 2rem;
  place-items: center;
  color: #54656f;
  border: 1px solid rgb(11 20 26 / 0.15);
  border-radius: 999px;
  transition:
    background-color 120ms ease,
    color 120ms ease;
}

.rotta-doc:hover .rotta-doc__download {
  color: #111b21;
  background: #fff;
}
</style>
