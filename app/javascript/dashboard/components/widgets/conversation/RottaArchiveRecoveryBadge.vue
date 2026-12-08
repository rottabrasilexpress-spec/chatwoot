<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { archiveRecovery } from 'dashboard/helper/rottaArchiveRecovery';

// Marks a conversation the client brought back from the archive into
// Caio Atenção, in the conversation list and in the conversation header.
const props = defineProps({
  conversation: { type: Object, default: () => ({}) },
  // The conversation list has little room: it shows the short text there.
  compact: { type: Boolean, default: false },
});

const { t } = useI18n();

const recovery = computed(() => archiveRecovery(props.conversation));

const formatDate = value => {
  const date = new Date(value);
  if (!value || Number.isNaN(date.getTime())) return '';
  return new Intl.DateTimeFormat('pt-BR', {
    timeZone: 'America/Sao_Paulo',
    dateStyle: 'short',
    timeStyle: 'short',
  }).format(date);
};

const tooltip = computed(() => {
  const archived = formatDate(recovery.value?.archivedAt);
  const recovered = formatDate(recovery.value?.recoveredAt);
  if (archived && recovered)
    return t('ROTTA_ARCHIVE_RECOVERY.DETAIL', { archived, recovered });
  return t('ROTTA_ARCHIVE_RECOVERY.DESCRIPTION');
});
</script>

<template>
  <span
    v-if="recovery"
    v-tooltip="tooltip"
    class="rotta-archive-recovery inline-flex h-5 shrink-0 items-center gap-1 rounded-md bg-n-brand/10 px-1.5 text-xs font-medium leading-none text-n-brand"
  >
    <Icon icon="i-lucide-archive-restore" class="size-3.5 shrink-0" />
    <span class="truncate">
      {{
        compact
          ? t('ROTTA_ARCHIVE_RECOVERY.SHORT')
          : t('ROTTA_ARCHIVE_RECOVERY.LABEL')
      }}
    </span>
  </span>
</template>
